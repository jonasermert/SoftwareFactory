import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  const key = 'demonested';
  late Directory base, root;
  late Dashboard app;
  late RowData admin;
  late (int, String) outcome;

  Future<void> open() async {
    app = await Dashboard.open(
      Directory('../..'),
      Directory(p.join(base.path, 'state')),
      desktopMode: true,
      checkFactory: (app) => FlutterChecks(
        app,
        execute: (dir, args, stop, log) async {
          log(outcome.$2, isError: false);
          return outcome.$1;
        },
      ),
    );
  }

  setUp(() async {
    base = Directory(
      Directory.systemTemp
          .createTempSync('setup guide ')
          .resolveSymbolicLinksSync(),
    );
    root = Directory(p.join(base.path, 'project'));
    final app0 = Directory(p.join(root.path, 'app'))
      ..createSync(recursive: true);
    File(p.join(app0.path, 'pubspec.yaml')).writeAsStringSync(
      'name: demonested\ndependencies:\n  flutter: {sdk: flutter}\n',
    );
    for (final args in [
      ['init', '-b', 'main'],
      ['remote', 'add', 'origin', 'git@github.com:sample_apps/demonested.git'],
      ['add', '.'],
      [
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.com',
        'commit',
        '-m',
        'start',
      ],
    ]) {
      final result = await Process.run('git', ['-C', root.path, ...args]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
    }
    await open();
    await app.access.bootstrap('tester', 'disposable password');
    admin = {'sid': 1, 'name': 'tester', 'role': 'admin', 'projects': []};
  });
  tearDown(() async {
    await app.close();
    await base.delete(recursive: true);
  });

  Future<RowData> board([RowData? user]) => app.snapshotFor(user ?? admin);
  Future<RowData> check() async {
    final row = await app.inspectFlutter(key);
    await app.checks.start(key, 'analyze', row['directory']);
    await app.checks.running;
    return (await board())['guide'];
  }

  test('follow the real state from an empty profile to the result', () async {
    final empty = (await board())['guide'];
    expect(empty['project'], isNull);
    expect(empty['tools'], isTrue);
    expect(empty, isNot(contains('check')));
    await app.checkouts.handle({
      'action': 'link',
      'key': key,
      'path': root.path,
    }, () async => admin);
    final connected = (await board())['guide'];
    expect(connected['project'], key);
    expect(connected['directory'], p.join(root.path, 'app'));
    expect(connected, isNot(contains('check')));

    // Without packages every import is a finding.
    expect(connected['packages'], isFalse);
    outcome = (1, '  error • Undefined name • lib/main.dart:1:1 • undefined\n');
    expect((await check())['check']['complete'], isFalse);
    final config = File(
      p.join(root.path, 'app', '.dart_tool', 'package_config.json'),
    )..createSync(recursive: true);
    final installed = (await board())['guide'];
    expect(installed['packages'], isTrue);
    expect(installed, isNot(contains('check')));
    config.setLastModifiedSync(DateTime(2020));

    // The tool failed before it looked at the code.
    outcome = (1, 'Error: No pubspec.lock found');
    expect((await check())['check'], {
      'mode': 'analyze',
      'status': 'failed',
      'complete': false,
    });
    outcome = (1, '  error • Undefined name • lib/main.dart:1:1 • undefined\n');
    expect((await check())['check']['complete'], isTrue);
    outcome = (0, 'No issues found!');
    expect((await check())['check'], {
      'mode': 'analyze',
      'status': 'passed',
      'complete': true,
    });
    root.renameSync(p.join(base.path, 'moved'));
    expect((await board())['guide']['directory'], isNull);
  });

  test('only administrators see and hide the guide', () async {
    final viewer = {'sid': 2, 'name': 'v', 'role': 'viewer', 'projects': []};
    expect(await board(viewer), isNot(contains('guide')));
    final hide = {'action': 'guide', 'hidden': true};
    expect(() => app.changeGuide(hide, viewer), throwsA(isA<Denied>()));
    expect(
      () => app.changeGuide({'action': 'guide', 'hidden': 'yes'}, admin),
      throwsFormatException,
    );
    for (var i = 0; i < 2; i++) app.changeGuide(hide, admin);
    expect(await board(), isNot(contains('guide')));
    await app.close();
    await open();
    expect((await board())['guideHidden'], isTrue);
    app.changeGuide({'action': 'guide', 'hidden': false}, admin);
    final shown = await board();
    expect(shown, contains('guide'));
    expect(shown, isNot(contains('guideHidden')));
  });

  test('a web server names the command that allows checks', () async {
    await app.close();
    app = await Dashboard.open(
      Directory('../..'),
      Directory(p.join(base.path, 'web')),
    );
    final guide = (await board())['guide'];
    expect(guide['tools'], isFalse);
    expect(guide['command'], contains('FACTORY_WEB_TOOLS'));
  });

  test('a container never shows the command of a local start', () async {
    await app.close();
    app = await Dashboard.open(
      Directory('../..'),
      Directory(p.join(base.path, 'container')),
      container: true,
    );
    final guide = (await board())['guide'];
    expect(guide['container'], isTrue);
    expect(guide, isNot(contains('command')));
    // The published image has no Flutter, a computer running tests does.
    expect(guide['flutter'], app.flutterMissing ? isFalse : isNull);
  });
}
