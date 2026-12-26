import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:test/test.dart';

void main() {
  const key = 'demoexpenses';
  const admin = <String, dynamic>{'name': 'tester', 'sid': 1, 'role': 'admin'};
  late Directory state, root;
  late Dashboard app;
  late FlutterChecks checks;
  late FlutterExecutor run;
  late Map<String, dynamic> req;
  late List<List<String>> calls;

  Future<void> git(List<String> args) async {
    final result = await Process.run('git', ['-C', root.path, ...args]);
    expect(result.exitCode, 0, reason: result.stderr);
  }

  setUp(() async {
    state = Directory.systemTemp.createTempSync('checks-');
    addTearDown(() => state.delete(recursive: true));
    root = Directory('${state.path}/repo')..createSync();
    root = Directory(root.resolveSymbolicLinksSync());
    File('${root.path}/pubspec.yaml').writeAsStringSync(
      'name: $key\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
    Directory('${root.path}/test').createSync();
    File('${root.path}/test/unit_test.dart')
        .writeAsStringSync('void main() {}\n');
    await git(['init', '-b', 'main']);
    await git([
      'remote',
      'add',
      'origin',
      'https://github.com/sample_apps/$key.git',
    ]);
    await git(['add', '.']);
    await git([
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.invalid',
      'commit',
      '-m',
      'fixture',
    ]);
    File('${state.path}/checkouts.json')
        .writeAsStringSync(jsonEncode({key: root.path}));
    calls = [];
    run = (dir, args, stop, log) async => 0;
    app = await Dashboard.open(
      Directory('../..'),
      state,
      desktopMode: true,
      checkFactory: (dashboard) => FlutterChecks(
        dashboard,
        execute: (dir, args, stop, log) {
          calls.add(args);
          return run(dir, args, stop, log);
        },
      ),
    );
    addTearDown(app.close);
    checks = app.checks;
    req = {
      'action': 'start',
      'key': key,
      'directory': root.path,
      'mode': 'test',
    };
  });
  Future<RowData> call([RowData patch = const {}]) =>
      checks.handle({...req, ...patch}, () async => admin);

  test('desktop admins may read history before linking a checkout', () async {
    const status = {'action': 'status', 'key': 'demonested'};
    expect((await call(status))['history'], isEmpty);
    await expectLater(
      checks.handle(status, () async => {...admin, 'role': 'operator'}),
      throwsA(isA<Denied>()),
    );
    for (final action in ['start', 'open', 'cancel', 'task', 'repairApply']) {
      await expectLater(
        call({...status, 'action': action}),
        throwsA(isA<Denied>()),
      );
    }
    await expectLater(
      call({...status, 'key': 'no-such-key'}),
      throwsA(isA<CheckFailure>()),
    );
    expect(calls, isEmpty);
  });

  test('fixed test argv, diagnosis, safe rerun and task creation', () async {
    run = (dir, args, stop, log) async {
      log(
        '00:01 +0 -1: test/unit_test.dart: Total (EUR) [E]\nExpected: 1\n(test/unit_test.dart:4:5)\npassword=hidden\n',
        isError: false,
      );
      return 1;
    };
    final id = (await call())['launched'];
    expect((await checks.running)!['status'], 'failed');
    final status = await call({'action': 'status'});
    expect(
      status['diagnosis']['findings'].single['target']['file'],
      'test/unit_test.dart',
    );
    expect(status['output'], isNot(contains('hidden')));
    final finding = {'selected': id, 'index': 0};
    expect((await call({...finding, 'action': 'task'}))['task'], 1);
    await call({...finding, 'action': 'rerun'});
    final result = await checks.running;
    expect(result!['rerunOf'], id);
    expect(calls.last, [
      'test',
      '--no-pub',
      '--reporter',
      'expanded',
      r'--name=^Total \(EUR\)$',
      'test/unit_test.dart',
    ]);
  });
  test('disallow unauthorized actors, origin drift, arbitrary modes and mismatched folders', () async {
    await expectLater(
      checks.handle(req, () async => {...admin, 'role': 'operator'}),
      throwsA(isA<Denied>()),
    );
    await expectLater(call({'mode': 'pub get'}), throwsA(isA<CheckFailure>()));
    await expectLater(
      call({'directory': state.path}),
      throwsA(isA<CheckFailure>()),
    );
    var count = 0;
    await expectLater(
      checks.handle(
        req,
        () async => count++ == 0 ? admin : {...admin, 'sid': 2},
      ),
      throwsA(isA<Denied>()),
    );
    await git([
      'remote',
      'set-url',
      'origin',
      'https://github.com/other/project',
    ]);
    await expectLater(call(), throwsA(isA<CheckFailure>()));
    expect(calls, isEmpty);
  });
  test(
    'bounded live logs, mutual exclusion and cancellation by exact ID',
    () async {
      final ready = Completer<void>();
      run = (dir, args, stop, log) async {
        log('x' * 30000 + '\nBearer private', isError: true);
        ready.complete();
        await stop.whenCancelled;
        throw const Cancelled();
      };
      final id = (await call())['launched'];
      await ready.future;
      final row = (await call({'action': 'status'}))['active'];
      expect(row['truncated'], true);
      expect(row['output'], isNot(contains('private')));
      await expectLater(call(), throwsA(isA<CheckFailure>()));
      await call({'action': 'cancel', 'id': 'wrong'});
      expect(checks.busy, true);
      await call({'action': 'cancel', 'id': id});
      expect((await checks.running)!['status'], 'cancelled');
    },
  );
  test('fresh coverage, package metadata filtering and benchmark replay protection', () async {
    run = (dir, args, stop, log) async {
      if (args.contains('--coverage')) {
        final folder = Directory('${dir.path}/coverage');
        if (!folder.existsSync()) {
          folder.createSync();
          File('${folder.path}/lcov.info')
              .writeAsStringSync('SF:lib/app.dart\nDA:1,1\nend_of_record\n');
        }
      } else if (args.contains('outdated')) {
        log(
          jsonEncode({
            'packages': [
              {
                'package': 'example',
                'kind': 'direct',
                'current': {'version': '1'},
                'latest': {'version': '2'},
                'url': 'https://private.invalid/sensitive-project-6042',
              },
            ],
          }),
          isError: false,
        );
      }
      return 0;
    };
    final id = (await call({
      'bench': {'count': 3},
    }))['launched'];
    await checks.running;
    final next = {
      'bench': {'count': 3, 'previous': id},
    };
    await call(next);
    await checks.running;
    await expectLater(call(next), throwsA(isA<CheckFailure>()));
    await call({'mode': 'outdated'});
    expect(
      jsonEncode(await checks.running),
      isNot(contains('https://private.invalid/sensitive-project-6042')),
    );
    await call({'mode': 'coverage'});
    expect((await checks.running)!['coverage']['covered'], 1);
    await call({'mode': 'coverage'});
    expect((await checks.running)!['status'], 'error');
  });

  group('monitor', () {
    late FlutterMonitor monitor;
    late RowData request;
    setUp(() {
      monitor = FlutterMonitor(app, checks);
      addTearDown(monitor.close);
      request = {
        'action': 'enable',
        'key': key,
        'directory': root.path,
        'branch': 'main',
        'watch': true,
        'minutes': 15,
        'mode': 'both',
      };
    });
    Future<RowData> configure([RowData patch = const {}]) =>
        monitor.handle({...request, ...patch}, () async => admin);
    RowData row() =>
        (monitor.status()['rows'] as List).singleWhere((r) => r['key'] == key);
    // Remaining desktop contracts from tests/test_monitoring.py.
    const series = {
      'action': 'benchEnable',
      'mode': 'analyze',
      'minutes': 60,
      'minimum': 90,
      'maximum': 0,
      'count': 3,
    };
    test('invalid schedules and benchmark limits never persist', () async {
      final invalid = throwsA(isA<CheckFailure>());
      for (final fields in [
        {'mode': 'shell'},
        {'minutes': 1},
        {'watch': 'yes'},
        {'branch': 'other'},
        {'directory': 'wrong'},
      ]) {
        await expectLater(configure(fields), invalid);
      }
      for (final fields in [
        {'count': 4},
        {'minimum': 101},
        {'maximum': -1},
        {'minutes': true},
        {'mode': 'both'},
        {'branch': 'other'},
      ]) {
        await expectLater(configure({...series, ...fields}), invalid);
      }
      expect(row()['plan'], isNull);
      expect(row()['benchmark'], isNull);
      expect(calls, isEmpty);
    });

    test(
      'changed origin blocks a due plan even with commit watch off',
      () async {
        await configure({'watch': false});
        final due = row()['plan']['due'] as int;
        await git([
          'remote',
          'set-url',
          'origin',
          'https://github.com/other/example',
        ]);
        await monitor.tick(due - 1);
        expect(row()['plan']['issue'], isNull);
        await monitor.tick(due);
        expect(row()['plan']['issue'], 'origin');
        expect(await app.checkoutHead(key), isNull);
        await git([
          'remote',
          'set-url',
          'origin',
          'https://github.com/sample_apps/$key.git',
        ]);
        await git([
          'remote',
          'set-url',
          '--push',
          'origin',
          'https://github.com/other/example',
        ]);
        await monitor.tick(due + 900);
        expect(row()['plan']['issue'], 'origin');
        expect(await app.checkoutHead(key), isNull);
        expect(calls, isEmpty);
      },
    );

    test(
      'benchmark rechecks cleanliness and branch at execution time',
      () async {
        final due = (await configure(series))['plan']['due'] as int;
        final extra = File('${root.path}/untracked')
          ..writeAsStringSync('dirty');
        await monitor.tick(due);
        expect(row()['benchmark']['issue'], 'dirty');
        extra.deleteSync();
        await git(['switch', '-c', 'other']);
        await monitor.tick(due + 3600);
        expect(row()['benchmark']['issue'], 'changed');
        expect(calls, isEmpty);
      },
    );

    test('disabling an active series prevents further attempts and partial history', () async {
      final due = (await configure(series))['plan']['due'] as int;
      final release = Completer<int>(), started = Completer<void>();
      run = (dir, args, stop, log) async {
        started.complete();
        return release.future;
      };
      final executing = monitor.tick(due);
      await started.future;
      try {
        await configure({'action': 'benchDisable'});
      } finally {
        release.complete(0);
      }
      await executing;
      expect(calls, hasLength(1));
      final status = await configure({'action': 'benchStatus'});
      expect(status['plan'], isNull);
      expect(status['history'], isEmpty);
    });

    test('imported history survives unlinking without exposing a checkout', () {
      File('${state.path}/checkouts.json').writeAsStringSync('{}');
      app.runs.createSync(recursive: true);
      File('${app.runs.path}/run.json').writeAsStringSync(
        jsonEncode({
          'project': key,
          'status': 'failed',
          'recordedAt': '2026-01-03T00:00:00Z',
          'steps': [
            {
              'argv': ['flutter', 'test'],
              'status': 'failed',
            },
          ],
        }),
      );
      final snapshot = row();
      expect(snapshot['directory'], isNull);
      expect(snapshot['failed'], 1);
      expect(snapshot['last']['trigger'], 'report');
      expect(snapshot['history'], isFalse);
    });

    test(
      'structured outdated data is private and separate from quality results',
      () async {
        run = (dir, args, stop, log) async {
          expect(args, ['pub', 'outdated', '--json']);
          log(
            jsonEncode({
              'packages': [
                for (final name in ['current', 'old'])
                  {
                    'package': name,
                    'kind': 'direct',
                    'current': {'version': '1.0.0'},
                    'latest': {'version': name == 'old' ? '2.0.0' : '1.0.0'},
                    'resolvable': {'version': '1.2.0'},
                    'url': 'https://private.invalid/example',
                  },
              ],
            }),
            isError: false,
          );
          return 0;
        };
        await call({'mode': 'outdated'});
        await checks.running;
        final snapshot = row();
        final package = snapshot['dependencies']['packages'].single;
        expect(package['name'], 'old');
        expect(package['latest'], '2.0.0');
        expect(package['resolvable'], '1.2.0');
        expect(jsonEncode(snapshot), isNot(contains('private.invalid')));
        expect(snapshot['passed'], 0);
        run = (dir, args, stop, log) async {
          log('network error', isError: false);
          return 0;
        };
        await call({'mode': 'outdated'});
        expect((await checks.running)!['status'], 'error');
      },
    );

    test(
      'desktop preview and serial benchmark share a worker with the timer',
      () async {
        final desktop = DesktopSession(app);
        Future<RowData> send(
          String path,
          RowData data, {
          int status = 200,
        }) async {
          final response = await desktop.dispatch(
            jsonEncode({'path': path, 'body': jsonEncode(data)}),
          );
          expect(response['status'], status, reason: '$path ${data['action']}');
          return response['body'];
        }

        await send('monitor', request, status: 401);
        await send('setup', {
          'name': 'admin',
          'password': 'temporary monitoring profile',
        });
        Future<RowData> action(RowData patch) =>
            send('monitor', {...request, ...patch});
        expect(await action({'action': 'preview'}), {
          'directory': root.path,
          'branch': 'main',
        });
        await action({'mode': 'test', 'watch': false});
        final due = (await action(series))['plan']['due'] as int;
        run = (dir, args, stop, log) async {
          log('private test output', isError: true);
          return args.first == 'test' ? 1 : 0;
        };
        await monitor.tick(due);
        expect(calls.map((args) => args.first), [
          'analyze',
          'analyze',
          'analyze',
          'test',
        ]);
        final archived = await action({'action': 'benchDisable'});
        expect(archived['history'].single['passed'], 3);
        final result = (await action({
          'action': 'status',
        }))['rows'].singleWhere((r) => r['key'] == key);
        expect(result['plan']['mode'], 'test');
        expect(result['benchmarkHistory'], isTrue);
        final alert = (await send('snapshot', {}))['monitorAlerts'].single;
        expect(alert['mode'], 'test');
        expect(alert, isNot(contains('directory')));
        expect(alert, isNot(contains('output')));
        expect(jsonEncode(alert), isNot(contains('private test output')));
      },
    );
    test(
      'duration and regressions compare only matching benchmark branches',
      () async {
        Future<void> cycle(String branch, {required bool slow}) async {
          final due =
              (await configure({
                    ...series,
                    'branch': branch,
                    'minimum': 50,
                    'maximum': slow ? 1 : 0,
                  }))['plan']['due']
                  as int;
          await monitor.tick(due);
        }

        await cycle('main', slow: false);
        await git(['switch', '-c', 'secondary']);
        run = (dir, args, stop, log) async {
          await Future<void>.delayed(const Duration(milliseconds: 1100));
          return calls.length == 4 ? 1 : 0;
        };
        await cycle('secondary', slow: true);
        await git(['switch', 'main']);
        run = (dir, args, stop, log) async => calls.length == 7 ? 1 : 0;
        await cycle('main', slow: false);
        final history =
            (await configure({'action': 'benchStatus'}))['history'] as List;
        expect(history.map((r) => r['branch']), ['main', 'secondary', 'main']);
        expect(history.map((r) => r['passed']), [2, 2, 3]);
        expect(history.map((r) => r['warning']), [
          'Success rate decreased',
          'Duration over time',
          '',
        ]);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test('separate dashboard processes claim the same due slot once', () async {
      await configure();
      final due = row()['plan']['due'];
      // Build once so both processes use the same private SQLite bundle.
      // Concurrent SDK invocations can replace the workspace asset manifest.
      final target = '${state.path}/probe';
      final build = await Process.run(Platform.resolvedExecutable, [
        'build',
        'cli',
        '--target',
        'test/fixtures/monitor.dart',
        '--output',
        target,
      ]);
      expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
      final binary =
          '$target/bundle/bin/monitor${Platform.isWindows ? '.exe' : ''}';
      final results = await Future.wait([
        for (var i = 0; i < 2; i++)
          Process.run(binary, [state.path, due.toString()]),
      ]);
      for (final r in results) {
        expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      }
      expect(File('${state.path}/launches').readAsLinesSync(), [
        'analyze',
        'test',
      ]);
      expect(row()['passed'], 2);
    }, timeout: const Timeout(Duration(minutes: 4)));

    test(
      'disable after a claim, keep history and prevent duplicate launches',
      () async {
        final second = FlutterMonitor(
          app,
          FlutterChecks(
            app,
            execute: (dir, args, stop, log) async {
              calls.add(args);
              return 0;
            },
          ),
        );
        addTearDown(second.close);
        await configure();
        final due = row()['plan']['due'] as int;
        await Future.wait([monitor.tick(due), second.tick(due)]);
        expect(calls.map((args) => args.first), ['analyze', 'test']);
        expect(row()['passed'], 2);
        expect(row()['plan']['due'], due + 900);
        expect(row()['last']['trigger'], 'timer');
        await configure({'action': 'disable'});
        await monitor.tick(due + 1000);
        expect(calls, hasLength(2));
        expect(row()['plan'], isNull);
        expect(row()['history'], isTrue);
      },
    );
    test('linked branch, early commit trigger, blocked changes and read-only viewer', () async {
      expect(await configure({'action': 'preview'}), {
        'branch': 'main',
        'directory': root.path,
      });
      await expectLater(
        monitor.handle(request, () async => {...admin, 'role': 'viewer'}),
        throwsA(isA<Denied>()),
      );
      await expectLater(
        configure({'minutes': 15.0}),
        throwsA(isA<CheckFailure>()),
      );
      await expectLater(
        configure({'branch': 'changed'}),
        throwsA(isA<CheckFailure>()),
      );
      await configure({'mode': 'test'});
      final due = row()['plan']['due'] as int;
      await monitor.tick(due - 60);
      expect(calls, isEmpty);
      await git([
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.invalid',
        'commit',
        '--allow-empty',
        '-m',
        'changed',
      ]);
      await monitor.tick(due - 60);
      expect(calls, hasLength(1));
      expect(row()['last']['trigger'], 'commit');
      await git(['checkout', '-b', 'other']);
      await monitor.tick(due + 900);
      expect(row()['plan']['issue'], 'changed');
      expect(calls, hasLength(1));
    });
    test(
      'revoked schedules cannot run the second step, busy worker skips tick',
      () async {
        await configure();
        final due = row()['plan']['due'] as int;
        final release = Completer<int>(), started = Completer<void>();
        run = (dir, args, stop, log) async {
          started.complete();
          return release.future;
        };
        final executing = monitor.tick(due);
        await started.future;
        await monitor.tick(due + 900);
        await configure({'action': 'disable'});
        release.complete(0);
        await executing;
        expect(calls, hasLength(1));
        expect(row()['plan'], isNull);
      },
    );
    test(
      'benchmark quotas and falling pass rate, durable warning after disable',
      () async {
        request.addAll({
          'action': 'benchEnable',
          'mode': 'test',
          'minutes': 60,
          'minimum': 90,
          'maximum': 0,
          'count': 3,
        });
        final dirty = File('${root.path}/untracked')..writeAsStringSync('x');
        await expectLater(
          configure(),
          throwsA(isA<CheckFailure>().having((e) => e.code, 'code', 'dirty')),
        );
        dirty.deleteSync();
        await expectLater(
          configure({'count': 1}),
          throwsA(isA<CheckFailure>()),
        );
        final plan = (await configure())['plan'];
        final due = plan['due'] as int;
        await monitor.tick(due);
        expect(calls, hasLength(3));
        run = (dir, args, stop, log) async => calls.length == 4 ? 1 : 0;
        await monitor.tick(due + 3600);
        final archived = await configure({'action': 'benchDisable'});
        expect(archived['plan'], isNull);
        expect(archived['history'], hasLength(2));
        expect(
          archived['history'].first['warning'],
          'Quota under target · Success rate decreased',
        );
        expect(archived['history'].first['passed'], 2);
        expect(row()['benchmarkHistory'], isTrue);
        final alerts = (await app.snapshotFor({
          ...admin,
          'projects': [],
        }))['monitorAlerts'];
        expect(alerts, hasLength(1));
        expect(alerts.single['status'], 'warning');
      },
    );
  });
  test('repair proposal, rerun and undo are bound to actor, branch, checkout and content', () async {
    await call();
    await checks.running;
    final file = File('${root.path}/test/unit_test.dart');
    const before = 'void main() {broken();}\r\n';
    file.writeAsStringSync(before);
    run = (dir, args, stop, log) async {
      log(
        '00:00 +0 -1: addition [E]\n Expected: 2\n test/unit_test.dart 1:8',
        isError: false,
      );
      return 1;
    };
    final id = (await call())['launched'];
    await checks.running;
    final input = {'selected': id, 'index': 0, 'point': 0};
    final preview = await call({...input, 'action': 'repairPreview'});
    expect(preview['changes'], contains('-void main() {}'));
    expect(preview['changes'], contains('+void main() {broken();}'));
    expect(file.readAsStringSync(), before);
    final token = preview['proposals'].single['token'];
    final apply = {
      ...input,
      'action': 'repairApply',
      'token': token,
      'after': 'arbitrary',
      'file': '../outside',
    };
    for (final invalid in [
      {'point': -1},
      {'token': 'bad'},
      {'selected': 'other'},
      {'directory': state.path},
    ]) {
      await expectLater(
        call({...apply, ...invalid}),
        throwsA(isA<CheckFailure>()),
      );
    }
    await git(['checkout', '-b', 'other']);
    await expectLater(call(apply), throwsA(isA<CheckFailure>()));
    await git(['checkout', 'main']);
    file.writeAsStringSync('$before// unrelated');
    await expectLater(call(apply), throwsA(isA<CheckFailure>()));
    file.writeAsStringSync(before);
    var count = 0;
    await expectLater(
      checks.handle({
        ...req,
        ...apply,
      }, () async => ++count < 3 ? admin : {...admin, 'role': 'viewer'}),
      throwsA(isA<Denied>()),
    );
    expect(file.readAsStringSync(), before);
    expect((await call({'action': 'status'}))['undo'], isNull);
    run = (dir, args, stop, log) async => 0;
    expect(await call(apply), {'applied': true, 'started': true});
    final rerun = await checks.running;
    expect(rerun!['trigger'], 'repair');
    expect(rerun['status'], 'passed');
    expect(calls.last, ['test', '--no-pub', '--reporter', 'expanded']);
    const after = 'void main() {}\r\n';
    expect(file.readAsStringSync(), after);
    final undo = {
      'action': 'repairUndo',
      'token': (await call({'action': 'status'}))['undo']['id'],
    };
    file.writeAsStringSync('$after// preserve');
    await expectLater(call(undo), throwsA(isA<CheckFailure>()));
    file.writeAsStringSync(after);
    expect(await call(undo), {'undone': true});
    expect(file.readAsStringSync(), before);
    expect((await call({'action': 'status'}))['undo'], isNull);
  });
  test('lint repair preserves UTF-8 BOM, surrounding edits, CRLF and rejects replay', () async {
    final file = File('${root.path}/test/unit_test.dart');
    const before = '\ufeff// unchanged\r\nnew Widget();\r\n';
    file.writeAsStringSync(before);
    run = (dir, args, stop, log) async {
      log(
        'info • redundant • test/unit_test.dart:2:1 • unnecessary_new\n',
        isError: false,
      );
      return 1;
    };
    final id = (await call({'mode': 'analyze'}))['launched'];
    await checks.running;
    final input = {'selected': id, 'index': 0, 'point': 0};
    final preview = await call({...input, 'action': 'repairPreview'});
    expect(preview['changes'], isNull);
    final apply = {
      ...input,
      'action': 'repairApply',
      'token': preview['proposals'].single['token'],
    };
    expect((await call(apply))['started'], true);
    await checks.running;
    expect(
      file.readAsBytesSync(),
      utf8.encode(before.replaceFirst('new ', '')),
    );
    await expectLater(call(apply), throwsA(isA<CheckFailure>()));
  });
  test(
    'repair rejects hardlinks, redirected files and oversized input',
    () async {
      run = (dir, args, stop, log) async {
        log(
          'info • redundant • test/unit_test.dart:1:1 • unnecessary_new\n',
          isError: false,
        );
        return 1;
      };
      final id = (await call({'mode': 'analyze'}))['launched'];
      await checks.running;
      final preview = {
        'selected': id,
        'index': 0,
        'point': 0,
        'action': 'repairPreview',
      };
      final file = File('${root.path}/test/unit_test.dart');
      for (final value in [
        'new a\x00',
        'x' * 262145,
        'x\n' * 4001,
        'x' * 1201,
      ]) {
        file.writeAsStringSync(value);
        await expectLater(call(preview), throwsA(isA<CheckFailure>()));
      }
      if (!Platform.isWindows) {
        final external = File('${state.path}/outside.dart')
          ..writeAsStringSync('new Widget();');
        file.deleteSync();
        expect(
          (await Process.run('ln', [external.path, file.path])).exitCode,
          0,
        );
        await expectLater(call(preview), throwsA(isA<CheckFailure>()));
        file.deleteSync();
        Link(file.path).createSync(external.path);
        await expectLater(call(preview), throwsA(isA<CheckFailure>()));
        expect(external.readAsStringSync(), 'new Widget();');
      }
    },
  );

  group('Desktop regression', () {
    Future<RowData> coverage(String? content, {int code = 0}) async {
      run = (dir, args, stop, log) async {
        expect(args, contains('--coverage'));
        if (content != null) {
          final info = File('${dir.path}/coverage/lcov.info')
            ..createSync(recursive: true);
          info.writeAsStringSync(content);
        }
        return code;
      };
      await call({'mode': 'coverage'});
      return (await checks.running)!;
    }

    void rejected(RowData result) {
      expect(result['status'], 'error');
      expect(result, isNot(contains('coverage')));
      expect(result['output'], contains('No new valid LCOV measurement'));
    }

    const lcov = 'SF:lib/add.dart\nDA:1,1\nDA:2,0\nend_of_record\n';
    test('test_coverage_requires_new_valid_evidence', () async {
      rejected(await coverage(null));
      final file = File('${root.path}/coverage/lcov.info')
        ..createSync(recursive: true);
      file.writeAsStringSync(lcov);
      rejected(await coverage(null));
      rejected(await coverage('DA:1,1\n'));
    });
    test('test_inconsistent_totals_never_enter_coverage_history', () async {
      rejected(
        await coverage('SF:a.dart\nDA:1,1\nLF:2\nLH:1\nend_of_record\n'),
      );
      final (rows, _) = checks.history(key, null);
      expect(rows.single, isNot(contains('coverage')));
    });
    test('test_coverage_distinguishes_report_from_process_failure', () async {
      final passed = await coverage(lcov);
      expect(passed['status'], 'passed');
      expect(passed['coverage']['percent'], 50);
      final failed = await coverage(lcov, code: 1);
      expect(failed['status'], 'failed');
      expect(failed, isNot(contains('coverage')));
    });
    test('test_console', () async {
      run = (dir, args, stop, log) async {
        log('\x1b[31mError\x1b[0m\r\nTOK', isError: true);
        log('EN=demo\nBearer ABC', isError: true);
        return 1;
      };
      await call();
      await checks.running;
      expect(checks.history(key, null).$2, 'Error\nTOKEN=***\nBearer ***');
    });
    test('test_storage_error_preserves_result_for_this_project_only', () async {
      Directory(checks.filename).createSync();
      run = (dir, args, stop, log) async =>
          throw const ProcessException('flutter', []);
      await call();
      await checks.running;
      expect((await call({'action': 'status'}))['unsaved']['status'], 'error');
      final other = await call({'action': 'status', 'key': 'demobooks'});
      expect(other['unsaved'], isNull);
      expect(other['history'], isEmpty);
      expect(other['error'], 'storage');
    });
    test('test_storage_and_isolation', () async {
      checks.history(key, null);
      final db = sqlite.sqlite3.open(checks.filename);
      try {
        db.execute('BEGIN IMMEDIATE');
        for (var i = 0; i < 51; i++) {
          db.execute('INSERT INTO checks VALUES(?,?,?,?)', [
            '$i',
            key,
            jsonEncode({
              'id': '$i',
              'key': key,
              'status': 'passed',
              'commit': 'a' * 40,
            }),
            'log $i',
          ]);
        }
        db.execute('COMMIT');
        final id = (await call())['launched'];
        await checks.running;
        expect(db.select('SELECT count(*) AS n FROM checks').single['n'], 50);
        final copy = FlutterChecks(app);
        addTearDown(copy.close);
        final (rows, output) = copy.history(key, '2');
        expect(rows, hasLength(50));
        expect(rows.first['id'], id);
        expect(output, 'log 2');
        expect(copy.history(key, '1').$2, isNull);
        final other = await call({
          'action': 'status',
          'key': 'demobooks',
          'selected': '2',
        });
        expect(other['history'], isEmpty);
        expect(other['output'], isNull);
      } finally {
        db.close();
      }
    });
    test('test_second_project_uses_its_own_worktree', () async {
      final second = Directory('${root.parent.path}/Library')..createSync();
      final other = second.resolveSymbolicLinksSync();
      File('$other/pubspec.yaml').writeAsStringSync(
        'name: demobooks\ndependencies:\n  flutter: {sdk: flutter}\n',
      );
      for (final args in [
        ['init', '-b', 'main'],
        ['remote', 'add', 'origin', 'git@github.com:sample_apps/demobooks.git'],
      ]) {
        expect((await Process.run('git', ['-C', other, ...args])).exitCode, 0);
      }
      File('${state.path}/checkouts.json')
          .writeAsStringSync(jsonEncode({key: root.path, 'demobooks': other}));
      final dirs = <String>[];
      run = (dir, args, stop, log) async {
        dirs.add(dir.path);
        throw const ProcessException('flutter', []);
      };
      for (final (project, path) in [('demobooks', other), (key, root.path)]) {
        await call({'key': project, 'directory': path, 'mode': 'analyze'});
        await checks.running;
        final row = checks.history(project, null).$1.single;
        expect(row['key'], project);
        expect(row['status'], 'error');
      }
      expect(dirs, [other, root.path]);
      expect(
        checks.history('demobooks', null).$1.single['commit'],
        '(initial)',
      );
      expect(await app.checkoutHead('demobooks'), isNull);
      await expectLater(
        app.inspectFlutter('demobooks'),
        throwsA(isA<CheckFailure>()),
      );
      await expectLater(
        call({
          'key': 'demobooks',
          'directory': other,
          'bench': {'count': 3},
        }),
        throwsA(isA<CheckFailure>()),
      );
      final changed = await Process.run('git', [
        '-C',
        other,
        'remote',
        'set-url',
        '--push',
        'origin',
        'https://github.com/other/untrusted',
      ]);
      expect(changed.exitCode, 0);
      await expectLater(
        call({'key': 'demobooks', 'directory': other}),
        throwsA(isA<CheckFailure>()),
      );
      expect(dirs, hasLength(2));
    });
    test(
      'test_bench_series_requires_same_clean_checkout_and_unique_predecessor',
      () async {
        run = (dir, args, stop, log) async => 1;
        Future<RowData> attempt([String? previous]) async {
          final launch = await call({
            'bench': {'count': 3, if (previous != null) 'previous': previous},
          });
          final row = (await checks.running)!;
          expect(row['id'], launch['launched']);
          expect(row['status'], 'failed');
          return row;
        }

        final first = await attempt();
        final second = await attempt(first['id']);
        expect(second['attempt'], 2);
        expect(second['series'], first['series']);
        final blocked = throwsA(isA<CheckFailure>());
        await expectLater(attempt(first['id']), blocked);
        final third = await attempt(second['id']);
        await expectLater(attempt(third['id']), blocked);
        await expectLater(
          call({
            'bench': {'count': 100},
          }),
          blocked,
        );
        final file = File('${root.path}/test/unit_test.dart');
        final bytes = file.readAsBytesSync();
        file.writeAsStringSync('changed');
        await expectLater(
          attempt(),
          throwsA(isA<CheckFailure>().having((e) => e.code, 'code', 'dirty')),
        );
        file.writeAsBytesSync(bytes);
        final next = await attempt();
        await git(['switch', '-c', 'different']);
        await expectLater(
          attempt(next['id']),
          throwsA(isA<CheckFailure>().having((e) => e.code, 'code', 'changed')),
        );
      },
    );
    test('test_admin_only', () async {
      final pipe = DesktopSession(app);
      Future<RowData> send(String path, RowData body) =>
          pipe.dispatch(jsonEncode({'path': path, 'body': jsonEncode(body)}));
      expect((await send('checks', req))['status'], 401);
      const password = 'local disposable test password';
      expect(
        (await send('setup', {
          'name': 'admin',
          'password': password,
        }))['status'],
        200,
      );
      expect(
        (await send('account', {
          'action': 'create',
          'name': 'viewer',
          'role': 'viewer',
          'projects': [key],
          'enabled': true,
          'password': password,
        }))['status'],
        200,
      );
      await send('account', {'action': 'logout'});
      expect(
        (await send('login', {
          'name': 'viewer',
          'password': password,
        }))['status'],
        200,
      );
      expect((await send('checks', req))['status'], 403);
      expect(app.checks.busy, false);
    });
  });
}
