@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart' show GitHubView;
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:test/test.dart';

class _LocalChecks extends FlutterChecks {
  _LocalChecks(super.app, {required super.execute, required super.editor});
  @override
  bool enabled = true;
}

void main() {
  const key = 'demomeals', other = 'demobooks';
  const password = 'local disposable only';
  const origin = 'http://127.0.0.1:8765';
  const projects = {
    key: {'repository': 'sample_apps/demomeals'},
    other: {'repository': 'sample_apps/demobooks'},
  };
  late Directory state, folder;
  late Dashboard app;
  late _LocalChecks checks;
  late Handler handler;
  late String? cookie;
  late List<(String, String, EditorLocation?)> opened;
  late List<(String, String)> executed;
  late List<String> queries;
  late int outcome;
  late bool offline;

  Future<RowData> post(
    String route,
    RowData body, {
    int status = 200,
    String? from = origin,
  }) async {
    final bytes = utf8.encode(jsonEncode(body));
    final result = await handler(
      Request(
        'POST',
        Uri.parse('$origin/api/$route'),
        headers: {
          'host': '127.0.0.1:8765',
          if (from != null) 'origin': from,
          if (cookie != null) 'cookie': cookie!,
          'content-type': 'application/json',
          'content-length': '${bytes.length}',
        },
        body: bytes,
      ),
    );
    final data = jsonDecode(await result.readAsString()) as RowData;
    expect(
      result.statusCode,
      status,
      reason: '$route ${body["action"]} ${data["error"]}',
    );
    if (result.headers['set-cookie'] case final value?)
      cookie = value.split(';').first;
    return data;
  }

  Future<void> login(String name) async {
    await post('login', {'name': name, 'password': password});
  }

  Future<void> viewer() async {
    await post('account', {
      'action': 'create',
      'name': 'viewer',
      'role': 'viewer',
      'enabled': true,
      'projects': [other],
      'password': password,
    });
    await login('viewer');
  }

  Future<RowData> view([String action = 'status']) =>
      post('overview', {'action': action});
  Future<RowData> refresh(String project) async {
    await view('refresh');
    await app.overview.running;
    return (await view())['rows'].firstWhere((row) => row['key'] == project);
  }

  Future<void> git(List<String> args) async {
    final result = await Process.run('git', ['-C', folder.path, ...args]);
    expect(result.exitCode, 0, reason: result.stderr);
  }

  Future<void> repo({bool commit = true}) async {
    Directory(p.join(folder.path, 'test')).createSync(recursive: true);
    File(p.join(folder.path, 'test', 'a_test.dart'))
        .writeAsStringSync('void main() {}\n');
    File(p.join(folder.path, 'pubspec.yaml')).writeAsStringSync(
      'name: demo_meals\ndependencies:\n  flutter: {sdk: flutter}\n',
    );
    await git(['init', '-b', 'main']);
    await git([
      'remote',
      'add',
      'origin',
      'https://github.com/sample_apps/demomeals.git',
    ]);
    if (commit) {
      await git(['add', '.']);
      await git([
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.invalid',
        'commit',
        '-m',
        'init',
      ]);
    }
  }

  void save(String id, RowData data, {String output = 'PRIVATE_LOG'}) {
    checks.history(key, null);
    final db = sqlite.sqlite3.open(checks.filename);
    try {
      db.execute('INSERT INTO checks VALUES(?,?,?,?)', [
        id,
        key,
        jsonEncode({
          'key': key,
          'directory': folder.path,
          'mode': 'test',
          'status': 'failed',
          'id': id,
          'commit': 'a' * 40,
          'branch': 'main',
          'started': DateTime.now().toUtc().toIso8601String(),
          'changes': 0,
          'seconds': 3,
          ...data,
        }),
        output,
      ]);
    } finally {
      db.close();
    }
  }

  setUp(() async {
    cookie = null;
    outcome = 0;
    offline = false;
    opened = [];
    executed = [];
    queries = [];
    state = Directory(
      Directory.systemTemp
          .createTempSync('overview-test-')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => state.delete(recursive: true));
    folder = Directory(p.join(state.path, 'work'))..createSync();
    final config = File(p.join(state.path, 'allowed.json'))
      ..writeAsStringSync(jsonEncode({key: folder.path}));
    app = await Dashboard.open(
      Directory('../..'),
      state,
      webCheckoutConfig: config,
      gitHubView: GitHubView(
        projects,
        projects.keys,
        {},
        countReader: (query) async {
          queries.add(query);
          if (offline) throw const SocketException('network');
          return {
            'data': {
              'p0': {
                'nameWithOwner': 'sample_apps/demobooks',
                'isFork': false,
                'pullRequests': {'totalCount': 37},
                'issues': {'totalCount': 51},
              },
            },
          };
        },
      ),
      checkFactory: (host) => checks = _LocalChecks(
        host,
        editor: (name, dir, point) async => opened.add((name, dir.path, point)),
        execute: (dir, args, stop, log) async {
          executed.add((dir.path, args.first));
          log('Test output', isError: false);
          return outcome;
        },
      ),
    );
    addTearDown(() => app.close());
    handler = app.handler(8765);
    await app.access.bootstrap('admin', password);
    await login('admin');
  });

  test('test_stored_location_task_and_scope', () async {
    await repo();
    save(
      'bad',
      {'changes': 1},
      output: '00:01 +0 -1: price [E]\n Expected: Private text\n test/a_test.dart 4:6',
    );
    save('single', {
      'status': 'passed',
      'target': {'name': 'price', 'file': 'test/a_test.dart'},
    });
    final row = (await view())['rows'].firstWhere((r) => r['key'] == key);
    expect(row['checks']['test']['status'], 'failed');
    expect(checks.summaries({key}), hasLength(1));
    final selection = {
      'key': key,
      'directory': folder.path,
      'selected': 'bad',
      'index': 0,
    };
    await post('checks', {
      ...selection,
      'action': 'source',
      'editor': 'Cursor.exe',
      'point': 0,
      'path': '/wrong',
    });
    final point = opened.single.$3!;
    expect(
      (point.file.path, point.line, point.column),
      (p.join(folder.path, 'test', 'a_test.dart'), 4, 6),
    );
    final task = {...selection, 'action': 'task'};
    expect(await post('checks', task), contains('task'));
    final description =
        (await app.board.graph()).values.single['description'] as String;
    expect(description, contains('test/a_test.dart:4:6'));
    expect(description.toLowerCase(), isNot(contains('private text')));
    expect((await post('checks', {...task, 'index': -1}))['error'], 'invalid');
    await viewer();
    await post('checks', task, status: 403);
  });
  test('test_scoped_counts_and_offline', () async {
    await viewer();
    final first = await refresh(other);
    expect((await view())['rows'], hasLength(1));
    expect(queries.single, isNot(contains('demomeals')));
    expect(first['github']['pulls'], 37);
    expect(first['local'], isNull);
    offline = true;
    final cache = (await refresh(other))['github'];
    expect(cache['status'], 'stale');
    expect(cache['issues'], 51);
    expect(cache['fetchedAt'], first['github']['fetchedAt']);
    app.github = GitHubView(projects, [], {});
    expect((await refresh(other))['github'], {'status': 'disabled'});
  });
  test('test_web_permissions_and_fixed_target', () async {
    await repo(commit: false);
    final open = {
      'action': 'open',
      'key': key,
      'directory': folder.path,
      'editor': 'Cursor.exe',
    };
    expect((await post('overview', open))['ok'], isTrue);
    expect(opened.single, ('Cursor.exe', folder.path, null));
    expect(
      (await post('overview', {...open, 'directory': '/wrong'}))['error'],
      'changed',
    );
    const status = {'action': 'status', 'key': key};
    expect((await post('checks', status))['history'], isEmpty);
    for (final (route, data) in [('overview', open), ('checks', status)]) {
      await post(route, data, from: 'https://other.invalid', status: 403);
    }
    await viewer();
    await post('overview', open, status: 403);
    expect((await view())['tools'], false);
    await post('checks', {
      'key': key,
      'action': 'start',
      'mode': 'test',
    }, status: 403);
    expect(opened, hasLength(1));
  });
  test('test_disabled_tools_and_unauthorized_project', () async {
    for (final invalid in [other, '../../secret']) {
      await post('checks', {'key': invalid, 'action': 'status'}, status: 403);
    }
    checks.enabled = false;
    await post('checks', {'key': key, 'action': 'status'}, status: 403);
    cookie = null;
    await post('checks', {'key': key, 'action': 'status'}, status: 401);
  });
  test('test_latest_by_mode_and_no_raw_logs', () async {
    save('0', {});
    save('1', {'status': 'passed'});
    save('2', {'mode': 'analyze'});
    final data = await view();
    expect(jsonEncode(data), isNot(contains('PRIVATE_LOG')));
    final row = data['rows'].firstWhere((r) => r['key'] == key);
    expect(row['checks']['test']['status'], 'passed');
    expect(row['checks']['analyze']['status'], 'failed');
  });
  test('test_scoped_web_reports_keep_both_modes', () async {
    app.runs.createSync(recursive: true);
    for (final (i, mode, outcome) in [
      (1, 'analyze', 'failed'),
      (2, 'test', 'passed'),
    ]) {
      File(p.join(app.runs.path, '$i.json')).writeAsStringSync(
        jsonEncode({
          'project': other,
          'recordedAt': '2026-01-0${i}T00:00:00Z',
          'status': outcome,
          'head': 'b' * 40,
          'steps': [
            {
              'argv': ['flutter', mode],
              'status': outcome,
            },
          ],
        }),
      );
    }
    await viewer();
    final row = (await view())['rows'].single;
    expect(row['checks']['test']['status'], 'passed');
    expect(row['checks']['analyze']['status'], 'failed');
    expect(row['report']['status'], 'passed');
  });
  test('test_web_checks_use_verified_root_and_keep_history', () async {
    await repo(commit: false);
    app.github = GitHubView(projects, [], {});
    expect((await refresh(key))['local']['directory'], folder.path);
    final data = {
      'key': key,
      'action': 'start',
      'mode': 'analyze',
      'directory': folder.path,
    };
    expect(
      (await post('checks', {...data, 'directory': '/wrong'}))['error'],
      'changed',
    );
    expect(
      (await post('checks', {...data, 'mode': 'shell'}))['error'],
      'invalid',
    );
    await post('checks', data);
    await checks.running;
    expect(
      (await post('checks', {'key': key, 'action': 'status'}))['output'],
      contains('Test output'),
    );
    expect((await refresh(key))['checks']['analyze']['status'], 'passed');
    expect(executed, [(folder.path, 'analyze')]);
    expect(await app.checkoutHead(key), isNull);
    // A changed directory and an untrusted repository have distinct errors.
    // Test the push and fetch URLs independently, even on an unborn branch.
    for (final push in [true, false]) {
      await git([
        'remote',
        'set-url',
        if (push) '--push',
        'origin',
        'https://github.com/other/untrusted',
      ]);
      final result = await post('checks', data);
      expect(result['error'], 'origin');
      expect(jsonEncode(result), isNot(contains('other/untrusted')));
      expect(executed, hasLength(1));
      await git([
        'remote',
        'set-url',
        if (push) '--push',
        'origin',
        'https://github.com/sample_apps/demomeals.git',
      ]);
    }
    await post('checks', data);
    await checks.running;
    expect(executed, hasLength(2));
  });
  test('test_web_monitor_uses_admin_and_operator_scope', () async {
    expect(
      (await post('monitor', {'action': 'status'}))['rows'].first['key'],
      key,
    );
    checks.enabled = false;
    await post('monitor', {
      'action': 'enable',
      'key': key,
      'mode': 'test',
      'minutes': 60,
      'watch': false,
    }, status: 403);
    await viewer();
    await post('monitor', {'action': 'status'}, status: 403);
    final snapshot = await handler(
      Request(
        'GET',
        Uri.parse('$origin/api/snapshot'),
        headers: {'host': '127.0.0.1:8765', 'cookie': cookie!},
      ),
    );
    expect(snapshot.statusCode, 200);
    expect(
      jsonDecode(await snapshot.readAsString()),
      isNot(contains('monitorAlerts')),
    );
  });
  test('test_web_benchmark_schedule_and_history', () async {
    await repo();
    outcome = 1;
    final config = {
      'key': key,
      'branch': 'main',
      'directory': folder.path,
      'mode': 'test',
      'count': 3,
      'minimum': 80,
      'maximum': 0,
      'minutes': 60,
    };
    final plan = await post('monitor', {'action': 'benchEnable', ...config});
    await app.monitor.tick(plan['plan']['due']);
    final result = await post('monitor', {'action': 'benchStatus', 'key': key});
    expect(result['history'].first['warning'], 'Quota under target');
    expect(jsonEncode(result), isNot(contains(folder.path)));
    expect(
      (await post('monitor', {'action': 'benchDisable', 'key': key}))['plan'],
      isNull,
    );
    await viewer();
    for (final action in ['benchEnable', 'benchStatus', 'benchDisable']) {
      await post('monitor', {'action': action, ...config}, status: 403);
    }
  });

  Future<RowData> desktop(String action) async {
    await app.close();
    app = await Dashboard.open(
      Directory('../..'),
      state,
      desktopMode: true,
      gitHubView: GitHubView({}, [], {}),
    );
    final pipe = DesktopSession(app);
    Future<RowData> invoke(String route, RowData body) async {
      final result = await pipe.dispatch(
        jsonEncode({'path': route, 'body': jsonEncode(body)}),
      );
      expect(result['status'], 200);
      return result['body'];
    }

    await invoke('login', {'name': 'admin', 'password': password});
    return invoke('overview', {'action': action});
  }

  test('test_desktop_uses_same_overview', () async {
    final web = await view();
    final data = await desktop('status');
    expect(data['tools'], true);
    expect(
      [for (final row in data['rows']) row['key']],
      [for (final row in web['rows']) row['key']],
    );
  });
  test('test_quality_portfolio_roles_scores_and_debt', () async {
    final now = DateTime.now()
        .toUtc()
        .subtract(const Duration(minutes: 1))
        .toIso8601String();
    app.runs.createSync(recursive: true);
    for (final project in [key, other]) {
      File(p.join(app.runs.path, '$project.json')).writeAsStringSync(
        jsonEncode({
          'project': project,
          'recordedAt': now,
          'head': 'b' * 40,
          'status': 'failed',
          'diagnosis': 'coverage',
          'coverage': {'covered': 4, 'total': 5, 'minimum': 90},
          'steps': [
            {
              'argv': ['flutter', 'analyze'],
              'status': 'passed',
            },
            {
              'argv': ['flutter', 'test', '--coverage'],
              'status': 'failed',
              'exit_code': 0,
            },
          ],
        }),
      );
    }
    await post('tasks', {
      'project': key,
      'title': 'Private refactor',
      'labels': ['tech-debt'],
    });
    await post('tasks', {
      'project': other,
      'title': 'Separate state',
      'category': 'Technical debt',
    });
    await post('tasks', {'project': other, 'title': 'Normal'});
    save('1', {
      'mode': 'outdated',
      'status': 'passed',
      'started': now,
      'commit': 'b' * 40,
      'packages': [
        {'name': 'ui', 'direct': true},
        {'name': 'indirect', 'direct': false},
      ],
    });
    final result = await view('quality');
    expect(jsonEncode(result), isNot(contains('PRIVATE_LOG')));
    final admin = result['rows'].firstWhere((r) => r['key'] == key);
    expect(admin['packages']['names'], ['ui']);
    expect(admin['score'], 94);
    await viewer();
    final row = (await view('quality'))['rows'].single;
    expect(row['key'], other);
    expect(row['directory'], isNull);
    expect(row['debt'].single['title'], 'Separate state');
    expect(row['coverage']['covered'], 4);
    expect(row['score'], 94);
    expect(jsonEncode(row), isNot(contains('Private refactor')));
  });
  test('test_quality_desktop_uses_full_checks_only', () async {
    save('1', {
      'mode': 'analyze',
      'findings': {'error': 1, 'warning': 2, 'info': 0},
    });
    save('2', {
      'mode': 'coverage',
      'status': 'passed',
      'coverage': {'covered': 2, 'total': 4, 'minimum': 0},
    });
    save('3', {
      'target': {'name': 'single'},
    });
    final row = (await desktop(
      'quality',
    ))['rows'].firstWhere((r) => r['key'] == key);
    expect(row['score'], 55);
    expect(row['findings']['warning'], 2);
    final days = row['days'] as Map;
    expect(
      days.values
          .expand((d) => (d as Map).values)
          .cast<int>()
          .fold<int>(0, (sum, n) => sum + n),
      2,
    );
    expect(jsonEncode(row), isNot(contains('PRIVATE_LOG')));
  });
}
