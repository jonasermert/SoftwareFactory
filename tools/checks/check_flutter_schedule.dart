import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;

import '../dart_distribution.dart' show run;

const _key = 'demonested';
const _admin = {'role': 'admin', 'sid': 1, 'name': 'admin'};

/// A new Flutter application is linked below a registered Git root. Exercise
/// the due slot without changing the system clock or waiting a full hour.
Future<void> _scheduled(Directory state, Directory package) async {
  final app = await Dashboard.open(Directory.current, state, desktopMode: true);
  try {
    Future<RowData> configure(String action) => app.monitor.handle({
      'key': _key,
      'action': action,
      'directory': package.path,
      'branch': 'main',
      'mode': 'test',
      'count': 3,
      'minimum': 100,
      'maximum': 0,
      'minutes': 60,
    }, () async => _admin);
    final plan = (await configure('benchEnable'))['plan'];
    final due = plan['due'] as int;
    await app.monitor.tick(due - 1);
    if (app.checks.history(_key, null).$1.isNotEmpty)
      throw StateError('Ran before due');
    await app.monitor.tick(due);
    await app.monitor.tick(due);
    final result = await configure('benchStatus');
    final rows = app.checks.history(_key, null).$1;
    if (result['plan']['issue'] != null ||
        result['history'].length != 1 ||
        result['history'].single['passed'] != 3 ||
        result['history'].single['warning'] != '' ||
        rows.length != 3 ||
        rows.any(
          (r) =>
              r['scheduled'] != true ||
              r['status'] != 'passed' ||
              r['directory'] != package.path,
        ) ||
        rows.map((r) => r['attempt']).join(',') != '3,2,1' ||
        rows.map((r) => r['series']).toSet().length != 1) {
      throw StateError(
        'Failed scheduled Flutter series, issue ${result["plan"]["issue"]}',
      );
    }
    await configure('benchDisable');
    stdout.writeln(
      'One scheduled series passed with three attempts and no duplicate.',
    );
  } finally {
    await app.close();
  }
}

/// Reopen through the actual packaged server, this time with Git available
/// and all Flutter launchers removed from PATH. History must stay readable.
Future<void> _withoutSdk(
  File engine,
  Directory state,
  Directory package,
) async {
  final separator = Platform.isWindows ? ';' : ':';
  final tool = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final path = Platform.environment['PATH']!
      .split(separator)
      .where(
        (dir) => p.isAbsolute(dir) && !File(p.join(dir, tool)).existsSync(),
      )
      .join(separator);
  final env = {...Platform.environment}
    ..removeWhere(
      (k, v) => [
        'PATH',
        'FLUTTER_ROOT',
        'FACTORY_STATE',
        'FACTORY_ROOT',
      ].contains(k.toUpperCase()),
    );
  final proc = await Process.start(
    engine.absolute.path,
    ['desktop'],
    environment: {
      ...env,
      'PATH': path,
      'FACTORY_LOCAL_SIGN_IN': '1',
      'FACTORY_STATE': state.path,
      'FACTORY_ROOT': Directory.current.path,
    },
    includeParentEnvironment: false,
  );
  final output = proc.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .map(jsonDecode)
      .toList();
  final errors = proc.stderr.drain<void>();
  try {
    for (final (route, data) in [
      ('setup', {'name': 'admin', 'password': 'disposable local validation'}),
      ('checks', {'key': _key, 'action': 'status'}),
      (
        'checks',
        {
          'key': _key,
          'action': 'start',
          'directory': package.path,
          'mode': 'analyze',
        },
      ),
      ('checks', {'key': _key, 'action': 'status'}),
    ]) {
      proc.stdin.writeln(jsonEncode({'path': route, 'body': jsonEncode(data)}));
    }
    await proc.stdin.close();
    if (await proc.exitCode.timeout(const Duration(minutes: 1)) != 0)
      throw StateError('Engine failed');
    await errors;
    final replies = await output;
    if (replies.length != 4 ||
        replies.any((r) => r['status'] != 200) ||
        replies[2]['body']['error'] != 'sdk') {
      throw StateError('Expected SDK refusal');
    }
    for (final index in [1, 3]) {
      final row = replies[index]['body'];
      if (row['startIssue'] != 'sdk' ||
          row['active'] != null ||
          row['history'].length != 3) {
        throw StateError('Missing SDK affected history');
      }
    }
    stdout.writeln('SDK refusal preserved all three runs.');
  } finally {
    proc.kill();
  }
}

Future<void> main(List<String> args) async {
  if (args.length == 1 && args.first == '--flutter-worker') {
    exitCode = await flutterWorker();
    return;
  }
  if (args.length != 1 || !File(args.first).existsSync())
    throw const FormatException('Pass the compiled server executable');
  final state = Directory(
    Directory.systemTemp
        .createTempSync('flutter schedule ')
        .resolveSymbolicLinksSync(),
  );
  try {
    final repo = Directory(p.join(state.path, 'Test Repo'));
    final app = Directory(p.join(repo.path, 'app'));
    Directory(p.join(app.path, 'test')).createSync(recursive: true);
    File(p.join(app.path, '.gitignore'))
        .writeAsStringSync('.dart_tool/\nbuild/\n');
    File(p.join(app.path, 'pubspec.yaml')).writeAsStringSync('''
name: demonested
environment:
  sdk: ^3.13.0
dependencies:
  flutter: {sdk: flutter}
dev_dependencies:
  flutter_test: {sdk: flutter}
''');
    File(p.join(app.path, 'test', 'demo_test.dart')).writeAsStringSync("""
import 'package:flutter_test/flutter_test.dart';
void main() {test('sum', () => expect(1 + 1, 2));}
""");
    File(p.join(state.path, 'checkouts.json'))
        .writeAsStringSync(jsonEncode({_key: repo.path}));
    await run(Platform.isWindows ? 'flutter.bat' : 'flutter', [
      '--suppress-analytics',
      'pub',
      'get',
      '--offline',
    ], cwd: app.path);
    if (!File(p.join(app.path, '.dart_tool', 'package_config.json'))
        .existsSync())
      throw StateError('Missing offline package configuration');
    for (final gitArgs in [
      ['init', '-b', 'main'],
      [
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/demonested.git',
      ],
      ['add', 'app'],
      [
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.invalid',
        'commit',
        '-m',
        'fixture',
      ],
    ]) {
      await run('git', gitArgs, cwd: repo.path);
    }
    await _scheduled(state, app);
    await _withoutSdk(File(args.first), state, app);
  } finally {
    await state.delete(recursive: true);
  }
}
