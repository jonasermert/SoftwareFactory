part of '../../factory_server.dart';

typedef MobileCommand = Future<String> Function(Directory, List<String>);

/// Only used with the fixed argv produced below. Drain both streams and
/// collect stdout alone for commands whose result is needed for validation.
Future<String> _mobileProcess(
  Directory root,
  List<String> args,
  Cancellation stop,
) async {
  final flutter = args.first == 'flutter';
  _allowed(
    const [
      'flutter',
      'xcrun',
      'xcode-select',
      'xcodebuild',
      'pod',
      'adb',
    ].contains(args.first),
  );
  final command = <String>[];
  if (flutter) {
    final bin = _tool(Platform.isWindows ? 'flutter.bat' : 'flutter');
    _allowed(bin != null);
    final sdk = _FlutterInstall.read('local=${File(bin!).parent.parent.path}');
    command.addAll([sdk.dart, sdk.snapshot, '--suppress-analytics']);
  } else {
    final path = _tool(Platform.isWindows ? '${args.first}.exe' : args.first);
    _allowed(path != null);
    command.add(path!);
  }
  final output = StringBuffer();
  final capture = !flutter && args.first != 'pod';
  final seconds = args.first == 'adb'
      ? args.contains('install')
            ? 180
            : args.contains('getprop') || args.last == 'devices'
            ? 10
            : 60
      : flutter && args.contains('test')
      ? 1200
      : 900;
  final code =
      await LocalProcesses(
        (line, {required isError}) {
          if (capture && !isError && output.length < 16 * 1024 * 1024)
            output.write(line);
        },
        environment: checkEnvironment(Platform.environment),
        inherit: false,
      ).run(
        Command('.', [...command, ...args.skip(1)]),
        root,
        Duration(seconds: seconds),
        stop,
      );
  if (code != 0) throw ProcessException(args.first, [], 'Tool failed', code);
  _allowed(output.length < 16 * 1024 * 1024, 'Tool output too large');
  return output.toString().trim();
}

Future<T> _withMobileCommands<T>(Future<T> Function(MobileCommand) use) async {
  final stop = Cancellation();
  final interrupt = ProcessSignal.sigint.watch().listen((_) => stop.cancel());
  try {
    return await use((cwd, args) {
      // Never abandon a created simulator on Ctrl+C. Finish creation to
      // obtain its id, then allow shutdown and deletion under a fresh token.
      final cleanup =
          args.first == 'xcrun' &&
          const ['create', 'shutdown', 'delete'].contains(args[2]);
      if (stop.cancelled && (!cleanup || args[2] == 'create'))
        throw const Cancelled();
      return _mobileProcess(cwd, args, cleanup ? Cancellation() : stop);
    });
  } finally {
    await interrupt.cancel();
  }
}

List<RowData> appleFailures(RowData tree, RowData mapping) {
  final result = <RowData>[];
  final nodes = (tree['testNodes'] as List).cast<RowData>().reversed.toList();
  while (nodes.isNotEmpty) {
    final RowData row = nodes.removeLast();
    if (row.containsKey('children'))
      nodes.addAll((row['children'] as List).cast<RowData>().reversed);
    if (row['nodeType'] != 'Test Case' || row['result'] != 'Failed') continue;
    final key = reports.populated(row['nodeIdentifier'])
        ? row['nodeIdentifier']
        : row['testIdentifier'];
    result.add({
      'test': key,
      'widget': mapping[key],
      'mapped': mapping.containsKey(key),
    });
  }
  return result;
}

void _appleScheme(String name) =>
    _allowed(RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_-]*$').hasMatch(name), 'scheme');

Future<RowData> lockedApplePackages(
  Directory root,
  String scheme,
  MobileCommand run,
) async {
  _appleScheme(scheme);
  final head = await _inspectGit(root, ['rev-parse', 'HEAD']);
  return _trialCopy(root, head, (copy) async {
    final ios = Directory(p.join(copy.path, 'ios'));
    _allowed(ios.existsSync() && _unlinked(ios));
    Future<Map<String, String>> signatures() async {
      final files = [File(p.join(ios.path, 'Podfile.lock'))];
      for (final entry in ios.listSync(followLinks: false)) {
        final ext = p.extension(entry.path);
        if (!['.xcworkspace', '.xcodeproj'].contains(ext)) continue;
        final lock = File(
          p.joinAll([
            entry.path,
            if (ext == '.xcodeproj') 'project.xcworkspace',
            'xcshareddata',
            'swiftpm',
            'Package.resolved',
          ]),
        );
        if (_featureType(lock.path) != FileSystemEntityType.notFound)
          files.add(lock);
      }
      _allowed(
        files.length >= 2,
        'Checked-in Podfile.lock and Package.resolved required',
      );
      final hashes = <String, String>{};
      for (final file in files) {
        _allowed(
          _featureType(file.path) == FileSystemEntityType.file &&
              _unlinked(file),
          'Linked or missing Apple lock',
        );
        hashes[p.relative(file.path, from: ios.path).replaceAll('\\', '/')] =
            await _labHash(file);
      }
      return hashes;
    }

    final initial = await signatures();
    await run(copy, ['flutter', 'pub', 'get', '--offline']);
    await run(ios, ['pod', 'install', '--deployment']);
    await run(ios, [
      'xcodebuild',
      '-resolvePackageDependencies',
      '-workspace',
      'Runner.xcworkspace',
      '-scheme',
      scheme,
      '-onlyUsePackageVersionsFromResolvedFile',
      '-disableAutomaticPackageResolution',
      '-clonedSourcePackagesDirPath',
      p.join(copy.path, 'packages-cache'),
    ]);
    _allowed(
      const MapEquality().equals(await signatures(), initial),
      'changed lockfile',
    );
    return <String, dynamic>{'commit': head, 'locks': initial};
  });
}

Future<RowData> probeApple(
  Directory folder,
  String runtime,
  String device,
  MobileCommand run, {
  String scheme = 'Runner',
  String language = 'de',
  String region = 'DE',
  String? test,
}) async {
  final root = Directory(folder.resolveSymbolicLinksSync());
  final workspace = Directory(p.join(root.path, 'ios', 'Runner.xcworkspace'));
  _allowed(
    workspace.existsSync() &&
        p.isWithin(root.path, workspace.resolveSymbolicLinksSync()),
    'workspace',
  );
  _allowed(
    RegExp(r'^[a-z]{2,3}$').hasMatch(language) &&
        RegExp(r'^[A-Z]{2}$').hasMatch(region),
    'locale',
  );
  _appleScheme(scheme);
  Future<String> sim(List<String> args) =>
      run(root, ['xcrun', 'simctl', ...args]);
  final developer = await run(root, ['xcode-select', '-p']);
  _allowed(developer.endsWith('/Contents/Developer'), 'Xcode selection');
  final schemes =
      jsonDecode(
            await run(root, [
              'xcodebuild',
              '-list',
              '-json',
              '-workspace',
              workspace.path,
              '-disableAutomaticPackageResolution',
            ]),
          )['workspace']['schemes']
          as List;
  _allowed(schemes.contains(scheme), 'scheme');
  final RowData inventory = jsonDecode(await sim(['list', '--json']));
  _allowed(
    runtime.contains('.iOS-') &&
        (inventory['runtimes'] as List).any(
          (r) => r['identifier'] == runtime && r['isAvailable'] == true,
        ),
    'iOS runtime',
  );
  _allowed(
    (inventory['devicetypes'] as List).any((d) => d['identifier'] == device),
    'device type',
  );
  final known = {
    for (final devices in (inventory['devices'] as RowData).values)
      for (final device in devices) (device['udid'] as String).toUpperCase(),
  };
  final locale = '${language}_$region';
  final report = <String, dynamic>{
    'runtime': runtime,
    'device': device,
    'scheme': scheme,
    'locale': locale,
    'executed': false,
  };
  if (test == null) return report;
  final file = File(p.join(root.path, test));
  final path = file.resolveSymbolicLinksSync();
  _allowed(
    file.existsSync() &&
        p.isWithin(p.join(root.path, 'integration_test'), path) &&
        path.endsWith('_test.dart'),
    'integration test',
  );
  final nonce = _random(16)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  final id = await sim(['create', 'factory-$nonce', device, runtime]);
  _allowed(
    RegExp(r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$')
            .hasMatch(id) &&
        !known.contains(id.toUpperCase()),
    'unexpected simulator',
  );
  try {
    await sim(['boot', id]);
    await sim(['bootstatus', id, '-b']);
    await sim(['privacy', id, 'reset', 'all']);
    await sim([
      'spawn',
      id,
      'defaults',
      'write',
      'NSGlobalDomain',
      'AppleLanguages',
      '($language)',
    ]);
    await sim([
      'spawn',
      id,
      'defaults',
      'write',
      'NSGlobalDomain',
      'AppleLocale',
      locale,
    ]);
    await sim(['shutdown', id]);
    await sim(['boot', id]);
    await sim(['bootstatus', id, '-b']);
    await run(root, [
      'flutter',
      'test',
      path,
      '-d',
      id,
      if (scheme != 'Runner') ...['--flavor', scheme],
    ]);
    report['executed'] = true;
  } finally {
    try {
      await sim(['shutdown', id]);
    } on ProcessException {
      // The simulator may already be stopped.
    } finally {
      await sim(['delete', id]);
    }
  }
  return report;
}

abstract interface class EmulatorSession {
  bool get stopped;
  Future<void> close();
}

class _LocalEmulator implements EmulatorSession {
  _LocalEmulator(this.child) {
    _exit = child.exitCode.then((_) {
      stopped = true;
    });
    _streams = Future.wait([
      child.stdout.drain<void>(),
      child.stderr.drain<void>(),
    ]);
  }
  final Process child;
  late final Future<void> _exit;
  late final Future<List<void>> _streams;
  @override
  bool stopped = false;

  static Future<EmulatorSession> start(List<String> args) async {
    final path = _tool(Platform.isWindows ? 'emulator.exe' : 'emulator');
    _allowed(path != null);
    final proc = await Process.start(
      path!,
      args.skip(1).toList(),
      environment: checkEnvironment(Platform.environment),
      includeParentEnvironment: false,
    );
    unawaited(proc.stdin.close());
    return _LocalEmulator(proc);
  }

  @override
  Future<void> close() async {
    if (!stopped) {
      child.kill();
      try {
        await _exit.timeout(const Duration(seconds: 15));
      } on TimeoutException {
        child.kill(ProcessSignal.sigkill);
        await _exit.timeout(const Duration(seconds: 10));
      }
    }
    await _streams.timeout(const Duration(seconds: 10));
  }
}

Future<RowData> exerciseEmulator(
  Directory folder,
  String avd,
  String snapshot,
  String test,
  MobileCommand run, {
  int port = 5556,
  Future<EmulatorSession> Function(List<String>) start = _LocalEmulator.start,
  Duration bootTimeout = const Duration(seconds: 180),
  Duration poll = const Duration(seconds: 1),
}) async {
  _allowed(
    [
      avd,
      snapshot,
    ].every(RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,80}$').hasMatch),
    'AVD or snapshot',
  );
  _allowed(port.isEven && port >= 5554 && port <= 5682, 'emulator port');
  final project = Directory(folder.resolveSymbolicLinksSync());
  final serial = 'emulator-$port';
  final args = _integrationArgs(test, serial);
  final file = File(p.joinAll([project.path, ...test.split('/')]));
  _allowed(file.existsSync() && _unlinked(file), 'integration test');
  return _withEmulator(
    project,
    avd,
    snapshot,
    run,
    port: port,
    start: start,
    bootTimeout: bootTimeout,
    poll: poll,
    use: (_) async {
      await run(project, ['flutter', ...args]);
      return {'test': test, 'requestedSnapshot': snapshot, 'passed': true};
    },
  );
}

/// Start an AVD whose changes are discarded, wait for Android and always stop
/// the owned process. Without a snapshot the device performs a cold boot.
Future<T> _withEmulator<T>(
  Directory project,
  String avd,
  String? snapshot,
  MobileCommand run, {
  required int port,
  required Future<EmulatorSession> Function(List<String>) start,
  required Duration bootTimeout,
  required Duration poll,
  required Future<T> Function(String serial) use,
}) async {
  final serial = 'emulator-$port';
  Future<String> adb(List<String> options) => run(project, ['adb', ...options]);
  final devices = await adb(['devices']);
  _allowed(
    !const LineSplitter()
        .convert(devices)
        .any((line) => line.trim().split(RegExp(r'\s+')).first == serial),
    'occupied',
  );
  final proc = await start([
    'emulator',
    '-avd',
    avd,
    '-port',
    '$port',
    if (snapshot == null) '-no-snapshot' else ...['-snapshot', snapshot],
    '-read-only',
    '-no-snapshot-save',
    '-no-window',
    '-no-audio',
  ]);
  try {
    final clock = Stopwatch()..start();
    while (true) {
      if (clock.elapsed >= bootTimeout) throw TimeoutException('boot');
      _allowed(!proc.stopped, 'emulator stopped');
      try {
        if (await adb([
              '-s',
              serial,
              'shell',
              'getprop',
              'sys.boot_completed',
            ]) ==
            '1')
          break;
      } on ProcessException {
        // ADB may report the new device offline during boot.
      }
      await Future<void>.delayed(poll);
    }
    _allowed(!proc.stopped, 'emulator stopped');
    final name = await adb(['-s', serial, 'emu', 'avd', 'name']);
    _allowed(
      !proc.stopped && const LineSplitter().convert(name).firstOrNull == avd,
      'unexpected AVD',
    );
    return await use(serial);
  } finally {
    await proc.close();
  }
}

Future<Object> mobileTools(String command, List<String> args) async {
  if (command == 'apple-evidence' && args.firstOrNull == 'failures') {
    _allowed(args.length == 3);
    return appleFailures(
      decodeUniqueJson(await File(args[1]).readAsString()) as RowData,
      decodeUniqueJson(await File(args[2]).readAsString()) as RowData,
    );
  }
  if (!const ['emulator-test', 'android-rehearsal'].contains(command))
    _allowed(Platform.isMacOS, 'macOS Required with Xcode');
  return _withMobileCommands<Object>((run) async {
    switch (command) {
      case 'apple-evidence':
        final options = (ArgParser()..addOption('scheme', defaultsTo: 'Runner'))
            .parse(args);
        _allowed(options.rest.length == 2 && options.rest[0] == 'resolve');
        return lockedApplePackages(
          Directory(options.rest[1]),
          options.option('scheme')!,
          run,
        );
      case 'apple-probe':
        final options =
            (ArgParser()
                  ..addOption('scheme', defaultsTo: 'Runner')
                  ..addOption('language', defaultsTo: 'de')
                  ..addOption('region', defaultsTo: 'DE')
                  ..addOption('test'))
                .parse(args);
        _allowed(options.rest.length == 3);
        return probeApple(
          Directory(options.rest.first),
          options.rest[1],
          options.rest[2],
          run,
          scheme: options.option('scheme')!,
          language: options.option('language')!,
          region: options.option('region')!,
          test: options.option('test'),
        );
      case 'emulator-test':
        final options =
            (ArgParser()
                  ..addOption('avd', mandatory: true)
                  ..addOption('snapshot', mandatory: true)
                  ..addOption('test', mandatory: true)
                  ..addOption('port', defaultsTo: '5556'))
                .parse(args);
        return exerciseEmulator(
          Directory(options.rest.single),
          options.option('avd')!,
          options.option('snapshot')!,
          options.option('test')!,
          run,
          port: int.parse(options.option('port')!),
        );
      case 'android-rehearsal':
        final options =
            (ArgParser()
                  ..addOption('avd', mandatory: true)
                  ..addOption('port', defaultsTo: '5556')
                  ..addOption('rounds', defaultsTo: '3')
                  ..addFlag('trusted', negatable: false))
                .parse(args);
        _allowed(
          options.flag('trusted'),
          'Confirm the reviewed APK files with --trusted',
        );
        return rehearseAndroid(
          File(options.rest.single),
          options.option('avd')!,
          run,
          port: int.parse(options.option('port')!),
          rounds: int.parse(options.option('rounds')!),
        );
      default:
        throw const FormatException();
    }
  });
}
