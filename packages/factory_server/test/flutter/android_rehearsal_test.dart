import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _demo = 'org.sample.demo', _live = 'org.sample.live';

class _App {
  _App(this.version);
  int version;
  List<String> cards = ['Konto Ada'];
  String draft = '';
  String? saved;
  int? process;
  bool granted = false;
}

/// Keeps just enough Android state to replay the sequence and inject faults.
class _Device implements EmulatorSession {
  _Device(this.fault);
  final String? fault;
  final apps = <String, _App>{};
  final commands = <String>[];
  String? front;
  int rotation = 0, processes = 100, closed = 0;
  @override
  bool stopped = false;
  @override
  Future<void> close() async {
    closed++;
    stopped = true;
  }

  Future<String> run(Directory root, List<String> args) async {
    expect(args.first, 'adb');
    if (args.last == 'devices') return '';
    expect(args.sublist(1, 3), ['-s', 'emulator-5556']);
    final rest = args.skip(3).toList();
    if (rest.last == 'sys.boot_completed') return '1';
    if (rest.first == 'emu') return 'TestPhone\nOK';
    if (rest.first == 'install') return _install(p.basename(rest.last));
    if (rest.first == 'exec-out') return _dump();
    expect(rest.first, 'shell');
    commands.add(rest.last);
    return _shell(rest.last);
  }

  String _install(String file) {
    final id = file == 'live.apk' ? _live : _demo;
    final version = file == 'new.apk' && fault != 'same version' ? 2 : 1;
    if (id == _live && fault == 'replaced variant') apps.remove(_demo);
    final known = apps[id];
    if (known == null) {
      apps[id] = _App(version);
    } else {
      known
        ..version = version
        ..process = null;
      if (fault == 'lost card') known.cards = ['Konto Ada'];
    }
    return 'Success';
  }

  String _dump() {
    final app = apps[front];
    String node(String type, String text, int y) =>
        '<node package="${front ?? 'launcher'}" class="$type" text="" '
        'content-desc="$text" bounds="[0,$y][100,${y + 10}]"/>';
    return 'noise<?xml version="1.0"?><hierarchy rotation="$rotation">'
        '${[
          if (app != null) ...[node('android.widget.EditText', app.draft, 0), node('android.widget.Button', 'Speichern', 20), for (final card in app.cards) node('android.view.View', card, 40), if (front == _live && fault == 'foreign data') node('android.view.View', apps[_demo]!.cards.last, 60)],
        ].join()}</hierarchy>dumped';
  }

  String _shell(String command) {
    final words = command.split(' ');
    final app = apps[words.last];
    switch (words.take(2).join(' ')) {
      case 'getprop ro.build.version.release':
        return '16';
      case 'pm list':
        return app == null
            ? ''
            : 'package:${words.last}\npackage:${words.last}.x';
      case 'cmd package':
        return 'priority=0\n${words.last}/org.sample.MainActivity';
      case 'am start':
        final id = words.last.split('/').first;
        final next = apps[id]!;
        if (next.process == null) {
          next
            ..process = processes++
            ..draft = fault == 'lost draft' ? '' : next.saved ?? '';
        }
        front = id;
      case 'input tap':
        if (words.last == '25') {
          final current = apps[front]!;
          current
            ..cards = [...current.cards, current.draft]
            ..draft = '';
        }
      case 'input text':
        apps[front]!.draft = words.last;
      case 'input keyevent':
        final current = apps[front];
        current?.saved = current.draft;
        front = null;
      case 'settings put':
        if (words[3] == 'user_rotation') rotation = int.parse(words.last);
      case 'am kill':
        if (fault != 'surviving process') app?.process = null;
      case 'am force-stop':
        app!
          ..process = null
          ..saved = null;
        front = null;
      case 'pm grant':
        apps[words[2]]!.granted = true;
      case 'pm revoke':
        final target = apps[words[2]]!;
        if (fault != 'kept permission') target.granted = false;
        target
          ..saved = target.draft
          ..process = null;
        front = null;
      case 'dumpsys package':
        return 'versionCode=${app!.version} minSdk=24\n'
            '${words.last == _demo ? 'android.permission.CAMERA: granted=${app.granted}' : ''}';
      default:
        if (words.first == 'pidof') return '${apps[words[1]]?.process ?? ''}';
        if (words.first == 'run-as') {
          if (fault == 'release build') return 'closed';
          final target = words[3].split('/')[4];
          return words[1] == target || fault == 'readable data'
              ? 'open'
              : 'closed';
        }
        if (words.first == 'getprop') return '16';
    }
    return '';
  }
}

void main() {
  late Directory root;
  late RowData plan;
  setUp(() {
    root = Directory(
      Directory.systemTemp
          .createTempSync('rehearsal-')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.deleteSync(recursive: true));
    for (final name in ['old', 'new', 'live'])
      File(p.join(root.path, '$name.apk')).writeAsStringSync(name);
    plan = {
      'application': _demo,
      'old': 'old.apk',
      'new': 'new.apk',
      'seed': 'Konto Ada',
      'save': 'Speichern',
      'permission': 'android.permission.CAMERA',
      'variant': {'application': _live, 'apk': 'live.apk'},
    };
  });

  Future<RowData> rehearse(_Device device, {int rounds = 2, int port = 5556}) {
    final file = File(p.join(root.path, 'plan.json'))
      ..writeAsStringSync(jsonEncode(plan));
    return rehearseAndroid(
      file,
      'TestPhone',
      device.run,
      port: port,
      rounds: rounds,
      patience: const Duration(milliseconds: 40),
      poll: const Duration(milliseconds: 1),
      start: (args) async {
        expect(
          args,
          containsAll(['-no-snapshot', '-read-only', '-no-snapshot-save']),
        );
        return device;
      },
    );
  }

  test('covers update, lifecycle, permission and both variants', () async {
    final device = _Device(null);
    final report = await rehearse(device);
    expect(report['passed'], true, reason: '${report['failed']}');
    expect(report['versions'], [1, 2]);
    expect(report['steps'], [
      'install',
      'update',
      'rotation',
      'background',
      'process-loss',
      'permission-withdrawal',
      'forced-stop',
      'variants',
    ]);
    expect(device.commands.where((c) => c == 'am kill $_demo'), hasLength(2));
    expect(device.closed, 1);
    expect(jsonEncode(report), isNot(contains('emulator-5556')));
  });

  for (final (fault, reason, steps) in [
    ('same version', 'No newer version installed', 1),
    ('lost card', 'Card missing after the update', 1),
    ('lost draft', 'Round 1 · Draft missing after process loss', 2),
    ('surviving process', 'Round 1 · Process was not stopped', 2),
    ('kept permission', 'Permission still granted', 5),
    ('replaced variant', 'Variants replace each other', 7),
    ('foreign data', 'Second variant shows foreign data', 7),
    ('release build', 'Debug builds required for the data check', 7),
    ('readable data', 'A variant can read foreign data', 7),
  ]) {
    test('reports $fault and stops the emulator', () async {
      final device = _Device(fault);
      final report = await rehearse(device);
      expect(report['passed'], false);
      expect(report['failed'], reason);
      expect(report['steps'], hasLength(steps));
      expect(device.closed, 1);
    });
  }

  test('an existing installation is never changed', () async {
    final device = _Device(null)..apps[_live] = _App(1);
    final report = await rehearse(device);
    expect(report['failed'], 'The test device already contains the app');
    expect(device.apps.keys, [_live]);
  });

  test('rejects unsafe plans before starting a device', () async {
    final device = _Device(null);
    for (final change in <RowData>[
      {'application': 'org.sample; reboot'},
      {'application': _live},
      {'permission': 'android.permission.CAMERA; reboot'},
      {'old': 'missing.apk'},
      {'old': 'plan.json'},
      {'seed': ''},
      {'extra': true},
    ]) {
      final original = plan;
      plan = {...plan, ...change};
      await expectLater(rehearse(device), throwsA(isA<Denied>()));
      plan = original;
    }
    await expectLater(rehearse(device, rounds: 0), throwsA(isA<Denied>()));
    await expectLater(rehearse(device, port: 5555), throwsA(isA<Denied>()));
    expect(device.closed, 0);
  });

  test('screen reader ignores other apps and broken dumps', () {
    expect(androidScreen('ERROR: could not get idle state.', _demo), isEmpty);
    expect(
      androidScreen(
        '<?xml version="1.0"?><hierarchy rotation="1">'
        '<node package="other" text="Card" bounds="[0,0][2,2]"/>'
        '<node package="$_demo" text="Card" class="android.widget.EditText" '
        'content-desc="Entwurf" bounds="[0,10][20,30]"/></hierarchy>',
        _demo,
      ),
      [
        {
          'label': 'Card\nEntwurf',
          'editable': true,
          'x': 10,
          'y': 20,
          'rotation': 1,
        },
      ],
    );
  });
}
