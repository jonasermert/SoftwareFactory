part of '../../factory_server.dart';

final _androidId = RegExp(r'^[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+$');

class _RehearsalGap implements Exception {
  const _RehearsalGap(this.reason);
  final String reason;
}

/// Visible nodes of one app, read from `uiautomator dump`.
List<RowData> androidScreen(String dump, String application) {
  final start = dump.indexOf('<?xml'), end = dump.lastIndexOf('</hierarchy>');
  if (start < 0 || end < start) return const [];
  final tree = XmlDocument.parse(dump.substring(start, end + 12)).rootElement;
  final result = <RowData>[];
  for (final node in tree.findAllElements('node')) {
    if (node.getAttribute('package') != application) continue;
    final area = RegExp(r'^\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]$')
        .firstMatch(node.getAttribute('bounds') ?? '');
    if (area == null) continue;
    int at(int index) => int.parse(area[index]!);
    result.add({
      'label': [
        node.getAttribute('text'),
        node.getAttribute('content-desc'),
      ].whereType<String>().where((text) => text.isNotEmpty).join('\n'),
      'editable': node.getAttribute('class') == 'android.widget.EditText',
      'x': (at(1) + at(3)) ~/ 2,
      'y': (at(2) + at(4)) ~/ 2,
      'rotation': int.tryParse(tree.getAttribute('rotation') ?? ''),
    });
  }
  return result;
}

RowData _rehearsalPlan(File file) {
  final plan = decodeUniqueJson(_featureText(file, 65536)) as RowData;
  const fields = {
    'application',
    'old',
    'new',
    'seed',
    'save',
    'permission',
    'variant',
  };
  _allowed(
    plan.length == fields.length && fields.every(plan.containsKey),
    'Rehearsal plan fields: ${fields.join(', ')}',
  );
  final variant = plan['variant'];
  _allowed(
    variant is RowData &&
        variant.length == 2 &&
        variant['application'] != plan['application'] &&
        [plan['application'], variant['application']].every(
          (id) => id is String && id.length <= 200 && _androidId.hasMatch(id),
        ),
    'Two distinct application IDs required',
  );
  _allowed(
    plan['permission'] is String &&
        RegExp(r'^android\.permission\.[A-Z_]{1,60}$')
            .hasMatch(plan['permission']) &&
        [plan['seed'], plan['save']].every(
          (label) => label is String && label.isNotEmpty && label.length <= 100,
        ),
    'Check permission, seed and save',
  );
  final folder = file.absolute.parent.path;
  String apk(Object? value) {
    _allowed(value is String && value.endsWith('.apk'), 'APK path required');
    final path = p.normalize(p.join(folder, value as String));
    _allowed(
      _featureType(path) == FileSystemEntityType.file && _unlinked(File(path)),
      'APK not found',
    );
    return path;
  }

  return {
    ...plan,
    'old': apk(plan['old']),
    'new': apk(plan['new']),
    'variant': {
      'application': variant['application'],
      'apk': apk(variant['apk']),
    },
  };
}

/// Installs two reviewed versions on a disposable emulator and exercises
/// update, rotation, background, process loss, permission withdrawal and a
/// second variant. The app needs one restorable text field.
Future<RowData> rehearseAndroid(
  File file,
  String avd,
  MobileCommand run, {
  int port = 5556,
  int rounds = 3,
  Future<EmulatorSession> Function(List<String>) start = _LocalEmulator.start,
  Duration bootTimeout = const Duration(seconds: 180),
  Duration patience = const Duration(seconds: 45),
  Duration poll = const Duration(seconds: 1),
}) async {
  _allowed(
    RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,80}$').hasMatch(avd),
    'AVD or snapshot',
  );
  _allowed(port.isEven && port >= 5554 && port <= 5682, 'emulator port');
  _allowed(rounds >= 1 && rounds <= 20, 'Choose 1 to 20 rounds');
  final plan = _rehearsalPlan(file);
  final hashes = {
    'old': await _labHash(File(plan['old'])),
    'new': await _labHash(File(plan['new'])),
    'variant': await _labHash(File(plan['variant']['apk'])),
  };
  final root = Directory(file.absolute.parent.resolveSymbolicLinksSync());
  return _withEmulator(
    root,
    avd,
    null,
    run,
    port: port,
    start: start,
    bootTimeout: bootTimeout,
    poll: poll,
    use: (serial) async {
      final device = _RehearsalDevice(
        (args) => run(root, ['adb', '-s', serial, ...args]),
        patience,
        poll,
      );
      final steps = <String>[];
      final report = <String, dynamic>{
        'device': 'Android-Emulator',
        'android': await device.shell('getprop ro.build.version.release'),
        'apks': hashes,
        'rounds': rounds,
        'steps': steps,
        'passed': false,
      };
      try {
        await device.exercise(plan, rounds, steps, report);
        report['passed'] = true;
      } on _RehearsalGap catch (gap) {
        report['failed'] = gap.reason;
      }
      return report;
    },
  );
}

class _RehearsalDevice {
  _RehearsalDevice(this.adb, this.patience, this.poll);
  final Future<String> Function(List<String>) adb;
  final Duration patience, poll;

  /// Callers only pass validated identifiers and fixed text.
  Future<String> shell(String command) => adb(['shell', command]);

  Future<T> until<T extends Object>(
    String reason,
    Future<T?> Function() probe,
  ) async {
    final clock = Stopwatch()..start();
    do {
      try {
        final value = await probe();
        if (value != null) return value;
      } on ProcessException {
        // The app or the accessibility service may still be starting.
      }
      await Future<void>.delayed(poll);
    } while (clock.elapsed < patience);
    throw _RehearsalGap(reason);
  }

  Future<List<RowData>> screen(String app) async =>
      androidScreen(await adb(['exec-out', 'uiautomator dump /dev/tty']), app);

  Future<RowData> shows(
    String app,
    String text,
    String reason, {
    bool editable = false,
    int? rotation,
  }) => until(
    reason,
    () async => (await screen(app)).firstWhereOrNull(
      (node) =>
          node['editable'] == editable &&
          (node['label'] as String).contains(text) &&
          (rotation == null || node['rotation'] == rotation),
    ),
  );

  Future<String> processId(String app) => shell('pidof $app || true');

  Future<void> gone(String app, String reason, {String? retry}) =>
      until(reason, () async {
        if (retry != null) await shell(retry);
        return (await processId(app)).isEmpty ? true : null;
      });

  Future<void> launch(String app) async {
    final activity = const LineSplitter()
        .convert(await shell('cmd package resolve-activity --brief $app'))
        .last
        .trim();
    if (!RegExp(r'^[A-Za-z0-9_.]+/[A-Za-z0-9_.]+$').hasMatch(activity) ||
        !activity.startsWith('$app/'))
      throw const _RehearsalGap('No launchable activity');
    await shell(
      'am start -W -a android.intent.action.MAIN '
      '-c android.intent.category.LAUNCHER -n $activity',
    );
  }

  Future<void> tap(RowData node) =>
      shell('input tap ${node['x']} ${node['y']}');

  Future<int> version(String app) async {
    final match = RegExp(r'versionCode=(\d+)')
        .firstMatch(await shell('dumpsys package $app'));
    if (match == null) throw const _RehearsalGap('Installed version not found');
    return int.parse(match[1]!);
  }

  Future<bool> installed(String app) async => const LineSplitter()
      .convert(await shell('pm list packages $app'))
      .any((line) => line.trim() == 'package:$app');

  Future<void> write(String app, String text) async {
    await tap(await shows(app, '', 'Text field not found', editable: true));
    await shell('input text $text');
    await shows(app, text, 'Draft was not entered', editable: true);
  }

  Future<void> exercise(
    RowData plan,
    int rounds,
    List<String> steps,
    RowData report,
  ) async {
    final String app = plan['application'], seed = plan['seed'];
    final String other = plan['variant']['application'];
    final String permission = plan['permission'];
    final code = _random(4)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final card = 'Card$code', draft = 'Draft$code';
    if (await installed(app) || await installed(other))
      throw const _RehearsalGap('The test device already contains the app');

    await adb(['install', plan['old']]);
    final before = await version(app);
    await launch(app);
    await shows(app, seed, 'Synthetic data missing after installation');
    steps.add('install');

    await write(app, card);
    await tap(await shows(app, plan['save'], 'Save action not found'));
    await shows(app, card, 'Card was not saved');
    await adb(['install', '-r', plan['new']]);
    final after = await version(app);
    report['versions'] = [before, after];
    if (after <= before)
      throw const _RehearsalGap('No newer version installed');
    await launch(app);
    await shows(app, card, 'Card missing after the update');
    await shows(app, seed, 'Synthetic data missing after the update');
    steps.add('update');

    // Two busy loops compete with the app and stop on their own.
    await shell(
      'for i in 1 2; do (timeout 600 sh -c "while :; do :; done" '
      '>/dev/null 2>&1 &); done',
    );
    await shell('settings put system accelerometer_rotation 0');
    await write(app, draft);
    for (var round = 1; round <= rounds; round++) {
      Future<void> kept(String state, {int? rotation}) => shows(
        app,
        draft,
        'Round $round · Draft missing after $state',
        editable: true,
        rotation: rotation,
      );
      for (final turn in [1, 0]) {
        await shell('settings put system user_rotation $turn');
        await kept('rotation', rotation: turn);
      }
      await shell('input keyevent KEYCODE_HOME');
      await until(
        'Round $round · App stayed in the foreground',
        () async => (await screen(app)).isEmpty ? true : null,
      );
      final process = await processId(app);
      await launch(app);
      await kept('background');
      if (process.isEmpty || await processId(app) != process)
        throw _RehearsalGap('Round $round · Process ended in the background');
      await shell('input keyevent KEYCODE_HOME');
      await gone(
        app,
        'Round $round · Process was not stopped',
        retry: 'am kill $app',
      );
      await launch(app);
      await kept('process loss');
      if (await processId(app) == process)
        throw _RehearsalGap('Round $round · Process did not restart');
    }
    steps.addAll(['rotation', 'background', 'process-loss']);

    await shell('pm grant $app $permission');
    Future<bool> granted() async =>
        RegExp('${RegExp.escape(permission)}: granted=true')
            .hasMatch(await shell('dumpsys package $app'));
    if (!await granted()) throw const _RehearsalGap('Permission not granted');
    await launch(app);
    await shows(app, card, 'Card missing before permission withdrawal');
    final process = await processId(app);
    await shell('pm revoke $app $permission');
    await until(
      'Process survived permission withdrawal',
      () async => await processId(app) != process ? true : null,
    );
    if (await granted()) throw const _RehearsalGap('Permission still granted');
    await launch(app);
    await shows(app, card, 'Card missing after permission withdrawal');
    steps.add('permission-withdrawal');

    await shell('am force-stop $app');
    await gone(app, 'Process survived the forced stop');
    await launch(app);
    await shows(app, card, 'Card missing after the forced stop');
    steps.add('forced-stop');

    await adb(['install', plan['variant']['apk']]);
    if (!await installed(app) || !await installed(other))
      throw const _RehearsalGap('Variants replace each other');
    await launch(other);
    await shows(other, seed, 'Second variant did not start');
    if ((await screen(other)).any((n) => (n['label'] as String).contains(card)))
      throw const _RehearsalGap('Second variant shows foreign data');
    // Debug builds allow run-as. The first two probes prove that it works.
    Future<bool> reads(String from, String target) async =>
        await shell(
          'run-as $from ls /data/user/0/$target/shared_prefs '
          '>/dev/null 2>&1 && echo open || echo closed',
        ) ==
        'open';
    if (!await reads(app, app) || !await reads(other, other))
      throw const _RehearsalGap('Debug builds required for the data check');
    if (await reads(app, other) || await reads(other, app))
      throw const _RehearsalGap('A variant can read foreign data');
    steps.add('variants');
  }
}
