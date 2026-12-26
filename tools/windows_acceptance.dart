import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';

import 'package:factory_core/platform_evidence.dart';
import 'package:factory_core/desktop_probe.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart' as win;

import 'dart_distribution.dart' show sourceRevision, windows;

void _require(bool ok, String step) {
  if (!ok) throw StateError('Platform check failed at $step');
}

String? installedDisplayVersion(bool trial) => using((arena) {
  final name = trial
      ? 'jonasermert.SoftwareFactory.DartTrial_is1'
      : 'jonasermert.SoftwareFactory_is1';
  final key = 'Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\$name';
  final handle = arena<ffi.Pointer>();
  final status = win.RegOpenKeyEx(
    win.HKEY_CURRENT_USER,
    win.PCWSTR(key.toNativeUtf16(allocator: arena)),
    0,
    win.KEY_READ,
    handle,
  );
  if (status == win.ERROR_FILE_NOT_FOUND) return null;
  _require(status == win.ERROR_SUCCESS, 'registry access');
  final entry = win.HKEY(handle.value);
  try {
    final bytes = arena<ffi.Uint32>()..value = 512;
    final result = arena<ffi.Uint16>(256);
    final read = win.RegGetValue(
      entry,
      null,
      win.PCWSTR('DisplayVersion'.toNativeUtf16(allocator: arena)),
      win.RRF_RT_REG_SZ,
      null,
      result,
      bytes,
    );
    _require(read == win.ERROR_SUCCESS, 'installed version');
    return result.cast<Utf16>().toDartString();
  } finally {
    win.RegCloseKey(entry);
  }
});

Future<Object> _fixture(DesktopProbe engine, Directory repo) async {
  final app = Directory(p.join(repo.path, 'app'));
  final tests = Directory(p.join(app.path, 'test'))
    ..createSync(recursive: true);
  File(p.join(app.path, 'pubspec.yaml')).writeAsStringSync('''
name: demonested
environment:
  sdk: ^3.5.0
dependencies:
  flutter: {sdk: flutter}
dev_dependencies:
  flutter_test: {sdk: flutter}
''');
  File(p.join(tests.path, 'probe_test.dart')).writeAsStringSync("""
import 'package:flutter_test/flutter_test.dart';
void main() {test('probe', () => expect(1 + 1, 2));}
""");
  for (final args in [
    ['git', 'init', '-b', 'main'],
    [
      'git',
      'remote',
      'add',
      'origin',
      'https://github.com/sample_apps/demonested.git',
    ],
    ['git', 'add', 'app'],
    [
      'git',
      '-c',
      'user.name=Probe',
      '-c',
      'user.email=probe@example.invalid',
      'commit',
      '-m',
      'probe',
    ],
    [Platform.isWindows ? 'flutter.bat' : 'flutter', 'pub', 'get', '--offline'],
  ]) {
    final child = await Process.start(
      args.first,
      args.skip(1).toList(),
      workingDirectory: args.first == 'git' ? repo.path : app.path,
      environment: {'CI': 'true', 'FLUTTER_SUPPRESS_ANALYTICS': 'true'},
    );
    unawaited(child.stdout.drain<void>());
    unawaited(child.stderr.drain<void>());
    try {
      _require(
        await child.exitCode.timeout(const Duration(minutes: 1)) == 0,
        args.first,
      );
    } finally {
      child.kill();
    }
  }
  await engine.call('checkouts', {
    'action': 'link',
    'key': 'demonested',
    'path': repo.path,
  });
  final id = (await engine.call('checks', {
    'action': 'start',
    'key': 'demonested',
    'mode': 'test',
    'directory': app.path,
  }))['launched'];
  _require(id != null, 'check identity');
  for (var i = 0; i < 120; i++) {
    final history =
        (await engine.call('checks', {
              'action': 'status',
              'key': 'demonested',
            }))['history']
            as List;
    if (history.isNotEmpty && history.first['id'] == id) {
      _require(history.first['status'] == 'passed', 'Flutter test');
      return id as Object;
    }
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  throw TimeoutException('Flutter timeout');
}

/// Exercise the installed engine only against a generated, private profile.
/// No OS claim is made here. Only the native wrapper may persist evidence.
Future<void> exerciseDesktop(
  File exe, {
  required String commit,
  required String version,
  required Future<void> Function(String, Future<void> Function()) measure,
  required bool trial,
}) async {
  final temp = await Directory.systemTemp.createTemp('desktop-acceptance-');
  final folder = Directory(temp.resolveSymbolicLinksSync());
  final profile = Directory(p.join(folder.path, 'profile'))..createSync();
  final random = Random.secure();
  final password = base64Url.encode(
    List.generate(24, (_) => random.nextInt(256)),
  );
  late Map selected;
  late Object checkId;
  DesktopProbe? active;
  Future<void> login(DesktopProbe engine, bool first) async {
    if (trial) await engine.expectStatus('snapshot', 401);
    await engine.call(first ? 'setup' : 'login', {
      'name': 'admin',
      'password': password,
    });
    _require(
      (await engine.call('snapshot'))['user']['role'] == 'admin',
      'administrator',
    );
    _require(
      (await engine.call('overview', {'action': 'acceptance'}))['current'] ==
          commit,
      'revision',
    );
    _require(
      (await engine.call('updates', {'action': 'version'}))['installed'] ==
          version,
      'version',
    );
  }

  Future<void> persisted() async {
    final tasks = (await active!.call('snapshot'))['tasks'] as List;
    tasks.sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    _require(
      tasks.length == 2 &&
          tasks.first['id'] == 1 &&
          tasks.first['project'] == 'demobooks' &&
          tasks.first['title'] == 'probe' &&
          tasks.first['revision'] == 2 &&
          tasks.first['events'].length == 2 &&
          tasks.first['events'].first['kind'] == 'comment' &&
          tasks.first['events'].first['message'] == 'probe' &&
          tasks.last['id'] == 2 &&
          tasks.last['title'] == 'later' &&
          tasks.last['project'] == 'demobooks' &&
          tasks.last['revision'] == 1,
      'persisted tasks',
    );
    final last = (await active!.call('checks', {
      'action': 'status',
      'key': 'demonested',
    }))['history'].first;
    _require(
      last['id'] == checkId && last['status'] == 'passed',
      'check history',
    );
  }

  Future<void> stop() async {
    final engine = active;
    active = null;
    await engine?.close();
  }

  try {
    await measure('login', () async {
      active = await DesktopProbe.start(exe, profile, trial);
      await login(active!, true);
    });
    await measure('flutter', () async {
      checkId = await _fixture(
        active!,
        Directory(p.join(folder.path, 'fixture')),
      );
    });
    await measure('backup', () async {
      final engine = active!;
      await engine.call('tasks', {'project': 'demobooks', 'title': 'probe'});
      await engine.call('tasks', {'id': 1, 'revision': 1, 'comment': 'probe'});
      final data = await engine.call('overview', {'action': 'createBackup'});
      final item = (data['backups'] as List).singleWhere(
        (r) => r['file'] == data['created'],
      );
      _require(item['eligible'] == true, 'eligible backup');
      await engine.call('tasks', {'project': 'demobooks', 'title': 'later'});
      selected = {'file': item['file'], 'sha256': item['sha256']};
      await stop();
    });
    await measure('restart', () async {
      active = await DesktopProbe.start(exe, profile, trial);
      _require(
        (await active!.call('status'))['components']['api'] == true,
        'API status',
      );
    });
    await measure('relogin', () => login(active!, false));
    await measure('persisted', () async {
      await persisted();
      if (trial) {
        await active!.expectStatus('tasks', 409, {
          'id': 1,
          'revision': 1,
          'comment': 'stale',
        });
        await persisted();
      }
    });
    await measure('rehearsal', () async {
      if (trial) {
        final wrong = await active!.call('overview', {
          'action': 'probeBackup',
          ...selected,
          'sha256': '0' * 64,
        });
        _require(
          wrong['error'] == 'backup-invalid' && !wrong.containsKey('report'),
          'reject changed digest',
        );
        await persisted();
      }
      final report = (await active!.call('overview', {
        'action': 'probeBackup',
        ...selected,
      }))['report'];
      _require(
        report['tasks'] == 1 &&
            report['comments'] == 1 &&
            report['sha256'] == selected['sha256'],
        'rehearsal',
      );
      await persisted();
      await stop();
      if (trial) {
        active = await DesktopProbe.start(exe, profile, trial);
        await login(active!, false);
        await persisted();
        await stop();
      }
    });
  } finally {
    try {
      await stop();
    } finally {
      await temp.delete(recursive: true);
    }
  }
}

Future<void> measureInstall(
  File exe,
  Future<void> Function() install, {
  required bool trial,
  required String mode,
}) async {
  _require(
    Platform.isWindows &&
        ffi.Abi.current() == ffi.Abi.windowsX64 &&
        !Platform.environment.containsKey('PROCESSOR_ARCHITEW6432') &&
        ['vm', 'hardware', 'emulated'].contains(mode),
    'Windows x64',
  );
  final sha = await sourceRevision();
  _require(sha.isNotEmpty, 'clean revision');
  final version = RegExp(r'^version: (\S+)', multiLine: true)
      .firstMatch(File('$windows/pubspec.yaml').readAsStringSync())![1]!
      .split('+')
      .first;
  final runtime = win.OsVersion.current;
  final evidence = PlatformEvidence(
    target: 'windows-amd64',
    mode: mode,
    commit: sha,
    version: version,
    runtime: '${runtime.major}.${runtime.minor}.${runtime.build}',
  );
  try {
    await evidence.measure('install', () async {
      await install();
      _require(installedDisplayVersion(trial) == version, 'installed version');
    });
    await exerciseDesktop(
      exe,
      trial: trial,
      commit: sha,
      version: version,
      measure: evidence.measure<void>,
    );
  } finally {
    await evidence.save(
      Directory(trial ? '.factory/dart-platform' : '.factory/platform'),
    );
  }
}

({bool trial, String mode}) parseObserver(List<String> args) {
  final reference = args.isNotEmpty && args.first == '--reference';
  final flags = reference ? args.sublist(1) : args;
  if (flags.length != 2 ||
      flags.first != '--mode' ||
      !['hardware', 'vm', 'emulated'].contains(flags.last)) {
    throw const FormatException(
      'Windows [--reference] --mode hardware|vm|emulated',
    );
  }
  return (trial: !reference, mode: flags.last);
}

Future<void> main(List<String> args) async {
  final options = parseObserver(args);
  if (!Platform.isWindows) throw StateError('Requires Windows x64');
  final app = Directory(
    p.join(
      Platform.environment['LOCALAPPDATA']!,
      'Programs',
      options.trial ? 'SoftwareFactory-Dart' : 'SoftwareFactory',
    ),
  );
  final exe = File(
    options.trial
        ? p.join(app.path, 'engine', 'bin', 'factory_server.exe')
        : p.join(app.path, 'engine', 'FactoryEngine.exe'),
  );
  _require(
    !app.existsSync() && installedDisplayVersion(options.trial) == null,
    'fresh Windows account',
  );
  await measureInstall(
    exe,
    () async {
      stdout.writeln(
        'Complete Setup in the default folder, leave the app closed and press Enter.',
      );
      _require(
        stdin.readLineSync() != null &&
            exe.existsSync() &&
            File(p.join(app.path, 'SoftwareFactory.exe')).existsSync(),
        'installation',
      );
    },
    trial: options.trial,
    mode: options.mode,
  );
}
