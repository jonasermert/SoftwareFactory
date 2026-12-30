import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart'
    show GitHubView, checkoutGit, readRuns;
import 'package:sqlite3/sqlite3.dart' as raw;
import 'package:factory_server/factory_server.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';

class _ReportMount implements Directory {
  _ReportMount(this.folder);
  final Directory folder;
  bool readable = true;
  @override
  String get path => folder.path;
  @override
  bool existsSync() => folder.existsSync();
  @override
  List<FileSystemEntity> listSync({
    bool recursive = false,
    bool followLinks = true,
  }) {
    if (!readable) throw FileSystemException('Permission denied', path);
    return folder.listSync(recursive: recursive, followLinks: followLinks);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory temp;
  late Dashboard app;
  late HttpServer server;
  late HttpClient client;
  late String host;
  String? cookie, etag;
  const login = {'name': 'tester', 'password': 'synthetic password only'};
  const card = {'project': 'softwarefactory', 'title': 'One'};
  setUp(() async {
    temp = Directory.systemTemp.createTempSync('dashboard-');
    final web = Directory('${temp.path}/web')..createSync();
    File('${web.path}/index.html').writeAsStringSync('Dashboard');
    app = await Dashboard.open(Directory('../..'), temp, web: web);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    io.serveRequests(server, app.handler(server.port));
    client = HttpClient()..findProxy = (_) => 'DIRECT';
    host = '127.0.0.1:${server.port}';
    cookie = null;
    etag = null;
  });
  tearDown(() async {
    client.close(force: true);
    await server.close(force: true);
    await app.close();
    temp.deleteSync(recursive: true);
  });
  Future<dynamic> request(
    String route, {
    Object? body,
    int status = 200,
    bool origin = true,
    String? sid,
    String? tag,
    String mime = 'application/json',
  }) async {
    final uri = Uri.http(host, '/api/$route');
    final req = await client.openUrl(body == null ? 'GET' : 'POST', uri);
    if (origin) req.headers.set('Origin', 'http://$host');
    if (cookie != null) req.headers.set('Cookie', cookie!);
    if (sid != null) req.headers.set('X-Factory-Session', sid);
    if (tag != null) req.headers.set('if-none-match', tag);
    if (body != null) {
      final bytes = utf8.encode(jsonEncode(body));
      req.headers.set('content-type', mime);
      req.contentLength = bytes.length;
      req.add(bytes);
    }
    final response = await req.close();
    final content = await utf8.decoder.bind(response).join();
    expect(response.statusCode, status, reason: '$route $content');
    expect(response.headers.value('X-Frame-Options'), 'DENY');
    if (response.headers.value('Set-Cookie') case final value?) {
      expect(value, contains('Path=/api; HttpOnly; SameSite=Strict; Max-Age='));
      cookie = value.split(';').first;
    }
    etag = response.headers.value('etag');
    return content.isEmpty ? null : jsonDecode(content);
  }

  Future<void> start() async {
    await app.access.bootstrap(login['name']!, login['password']!);
    await request('login', body: login);
  }

  test('replay all recorded loopback cases and enforce host, size, type and session', () async {
    final cases = jsonDecode(
      File('../../docs/contracts/http.json').readAsStringSync(),
    ) as List;
    for (final (i, item) in cases.indexed) {
      if (i == 4)
        await app.access.bootstrap(login['name']!, login['password']!);
      final actual = await request(
        item['route'],
        body: item['body'],
        status: item['status'],
        origin: item['origin'],
      );
      if (item['response'] != null) expect(actual, item['response']);
    }
    expect(
      (await app.handler(server.port)(
        shelf.Request(
          'GET',
          Uri.http(host, '/api/health'),
          headers: {'host': 'foreign'},
        ),
      )).statusCode,
      403,
    );
    await request('tasks', body: card, mime: 'text/plain', status: 415);
    await request('tasks', body: {'title': 'a' * 65537}, status: 413);
    await request('tasks', body: [1], status: 400);
    await request('snapshot', sid: '2', status: 401);
    final initial = await request('snapshot', sid: '1');
    expect(initial['user']['name'], 'tester');
    expect(initial['agents'], isNotEmpty);
    expect(initial['firstRun'], 'task');
    expect(etag, isNotNull);
    await request('snapshot', tag: etag, status: 304);
    final monitor = await request('monitor', body: {'action': 'status'});
    expect(monitor['rows'], isEmpty);
    expect(monitor['issue'], isNull);
    final catalog = await request(
      'overview',
      body: {'action': 'cli', 'op': 'list'},
    );
    expect(catalog['schema'], cliSchema);
    expect(catalog['jobs'], isEmpty);
    final disabled = await request(
      'knowledge',
      body: {'project': 'softwarefactory', 'mode': 'literal', 'query': 'test'},
    );
    expect(disabled, {'status': 'disabled', 'hits': []});
    await request(
      'knowledge',
      body: {'project': 'softwarefactory', 'mode': 'literal'},
      status: 400,
    );
    await request('account', body: {'action': 'logout'});
    await request('snapshot', status: 401);
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('first run follows only active todo tasks on the web', () async {
    final setup = await request('snapshot', status: 401);
    expect(setup['error'], 'setup');
    expect(setup, contains('localTools'));
    await start();
    Future<void> check(String step) async {
      expect(await request('snapshot'), containsPair('firstRun', step));
    }

    await check('task');
    await request('tasks', body: card);
    await check('order');
    await request('tasks', body: {'id': 1, 'from': 'todo', 'state': 'done'});
    await check('task');
    await request('tasks', body: {...card, 'title': 'Second'});
    await check('order');
    await request(
      'tasks',
      body: {
        'id': 2,
        'revision': 1,
        'patch': {'archived': true},
      },
    );
    await check('task');
  });

  test(
    'write races, dependency cycles and forbidden edits roll back',
    () async {
      await start();
      final result = await request('tasks', body: card);
      expect(result['tasks'].single['revision'], 1);
      await request(
        'tasks',
        body: {
          ...card,
          'title': 'Two',
          'dependsOn': [1],
        },
      );
      await request(
        'tasks',
        body: {
          'id': 2,
          'revision': 1,
          'patch': {'state': 'done'},
        },
        status: 400,
      );
      await request(
        'tasks',
        body: {
          'id': 1,
          'revision': 1,
          'patch': {
            'dependsOn': [2],
          },
        },
        status: 400,
      );
      await request(
        'tasks',
        body: {'id': 1, 'revision': 1, 'comment': 'recorded'},
      );
      await request(
        'tasks',
        body: {'id': 1, 'revision': 1, 'comment': 'stale'},
        status: 409,
      );
      final state = await request('snapshot');
      expect(state['tasks'].first['blocked'], true);
      expect(state['tasks'].last['events'], hasLength(2));
      final user = {
        'action': 'create',
        'name': 'viewer',
        'role': 'viewer',
        'projects': ['demoexpenses'],
        'enabled': true,
        'password': login['password'],
      };
      await request('account', body: user);
      await request('login', body: {...login, 'name': 'viewer'});
      final scoped = await request('snapshot');
      expect(scoped['tasks'], isEmpty);
      expect(scoped['projects'].single['key'], 'demoexpenses');
      expect(scoped.containsKey('monitorAlerts'), isFalse);
      await request(
        'knowledge',
        body: {
          'project': 'softwarefactory',
          'mode': 'literal',
          'query': 'test',
        },
        status: 403,
      );
      await request('monitor', body: {'action': 'status'}, status: 403);
      await request(
        'overview',
        body: {'action': 'cli', 'op': 'list'},
        status: 403,
      );
      await request(
        'github',
        body: {'project': 'softwarefactory'},
        status: 403,
      );
      await request(
        'analytics',
        body: {'unit': 'day', 'project': 'softwarefactory'},
        status: 403,
      );
      await request(
        'analytics',
        body: {'unit': 'bogus', 'project': null},
        status: 400,
      );
      final report = await request(
        'analytics',
        body: {'unit': 'month', 'project': null},
      );
      expect(report['report']['timeline'], hasLength(12));
      expect(report['csv'], startsWith('unit,project,asOf,group,key,'));
      await request('tasks', body: card, status: 403);
      await request(
        'account',
        body: {'action': 'revoke', 'sid': 1},
        status: 403,
      );
      await request('overview', body: {'action': 'createBackup'}, status: 403);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test('milestone tokens match Python including Unicode, revisions and stale checks', () async {
    await start();
    await request('tasks', body: card);
    final plan = {
      'action': 'saveMilestone',
      'project': 'softwarefactory',
      'milestone': null,
      'token': null,
      'goal': 'Grüße 👋',
      'start': '2026-12-01',
      'end': '2026-12-30',
      'cards': [
        {'id': 1, 'revision': 1},
      ],
    };
    final result = await request('tasks', body: plan);
    final token = result['milestones'].single['token'];
    expect(
      token,
      '38a6f22a0b691d19d43c2f08c571c8be2a2082590301b108fc415ec4698d774f',
    );
    await request(
      'tasks',
      body: {...plan, 'milestone': 1, 'token': 'stale'},
      status: 409,
    );
    final closed = await request(
      'tasks',
      body: {
        'action': 'closeMilestone',
        'project': 'softwarefactory',
        'milestone': 1,
        'token': token,
        'confirm': true,
        'target': null,
        'targetToken': null,
      },
    );
    expect(closed['tasks'].single['milestone'], isNull);
    expect(closed['milestones'].single['closed'], true);
    final backup = await request('overview', body: {'action': 'createBackup'});
    final item = backup['backups'].single;
    expect(item['eligible'], isTrue);
    final probe = {
      'action': 'probeBackup',
      'file': item['file'],
      'sha256': item['sha256'],
    };
    final resultProbe = await request('overview', body: probe);
    expect(resultProbe['report']['tasks'], 1);
    expect(
      (await request(
        'overview',
        body: {...probe, 'sha256': '0' * 64},
      ))['error'],
      'backup-invalid',
    );
    await request(
      'storage',
      body: {'action': 'restore', 'file': item['file'], 'confirm': true},
      status: 404,
    );
    await request(
      'overview',
      body: {'action': 'restore', 'file': item['file'], 'confirm': true},
      status: 404,
    );
  });
  test('task entry serves only the shell on cold visit and reload', () async {
    for (final path in [
      '/tasks/42',
      '/tasks/42',
      '/tasks/0',
      '/tasks/01',
      '/tasks/other',
      '/tasks/42/edit',
    ]) {
      final req = await client.getUrl(Uri.http(host, path));
      req.followRedirects = false;
      final response = await req.close();
      final text = await utf8.decoder.bind(response).join();
      if (path == '/tasks/42') {
        expect(response.statusCode, 200);
        expect(text, 'Dashboard');
        expect(response.headers.value('cache-control'), 'no-store');
      } else {
        expect(response.statusCode, 404);
      }
    }
  });
  test(
    'status deep link serves Flutter without a path-changing redirect',
    () async {
      final req = await client.getUrl(Uri.http(host, '/status'));
      req.followRedirects = false;
      final response = await req.close();
      expect(response.statusCode, 200);
      expect(await utf8.decoder.bind(response).join(), 'Dashboard');
    },
  );
  test('legacy bulletin field translation never modifies the stored German incident', () async {
    final original = jsonEncode({
      'component': 'api',
      'severity': 'hoch',
      'stage': 'Beobachtung',
      'at': 123,
      'published': 'Monitoring',
      'notes': ['internal'],
      'owner': 'operator',
    });
    await app.db.customStatement('INSERT INTO operations VALUES (?,?,?,?)', [
      'demo',
      'bulletin',
      'compat',
      original,
    ]);
    final status = await request('status');
    expect(status['bulletins'], [
      {
        'component': 'api',
        'severity': 'high',
        'stage': 'Observation',
        'at': 123,
        'published': 'Monitoring',
      },
    ]);
    final rows = await app.db.rows(
      "SELECT body FROM operations WHERE kind='bulletin'",
    );
    expect(rows.single['body'], original);
  });

  test('service checks disclose only public bulletin fields and count each minute once', () async {
    await app.db.customStatement('INSERT INTO operations VALUES (?,?,?,?)', [
      'demo',
      'bulletin',
      'x',
      jsonEncode({
        'stage': 'Behoben',
        'severity': 'hoch',
        'component': 'board',
        'published': 'fixed',
        'at': 1,
        'owner': 'private',
      }),
    ]);
    await request('status');
    final status = await request('status');
    expect(status['components']['api'], true);
    expect(status['history']['api'].values.first, [1, 1]);
    expect(status['bulletins'].single['stage'], 'Fixed');
    expect(jsonEncode(status), isNot(contains('private')));
  });
  test('web cannot inherit desktop checkout paths', () async {
    File('${temp.path}/checkouts.json').writeAsStringSync(
      jsonEncode({'softwarefactory': Directory('../..').absolute.path}),
    );
    if (app.webCheckouts.isEmpty)
      expect(await app.checkoutHead('softwarefactory'), isNull);
  });
  test('report arrivals, same-size replacements and removals invalidate the private ETag', () async {
    await start();
    await request('snapshot');
    final empty = etag!;
    expect(await request('snapshot', tag: empty, status: 304), isNull);
    final folder = app.runs..createSync(recursive: true);
    final file = File('${folder.path}/private-name.json');
    String report(String state) => jsonEncode({
      'project': 'demo',
      'recordedAt': '2026-12-18T10:00:00Z',
      'status': state,
    });
    final stamp = DateTime.utc(2026, 1, 1);
    file.writeAsStringSync(report('failed'));
    file.setLastModifiedSync(stamp);
    final first = await request('snapshot', tag: empty);
    final before = etag!;
    expect(jsonEncode(first), isNot(contains('private-name')));
    expect(first['runs'].single['status'], 'failed');
    expect(await request('snapshot', tag: before, status: 304), isNull);
    expect(etag, before);
    final temp = File('${folder.path}/replacement.tmp')
      ..writeAsStringSync(report('passed'));
    temp.setLastModifiedSync(stamp);
    expect(temp.lengthSync(), file.lengthSync());
    temp.renameSync(file.path);
    final second = await request('snapshot', tag: before);
    final after = etag!;
    expect(second['runs'].single['runId'], first['runs'].single['runId']);
    expect(second['runs'].single['status'], 'passed');
    file.deleteSync();
    expect((await request('snapshot', tag: after))['runs'], isEmpty);
    expect(etag, empty);
  });
  test('same-second run IDs, UTC, malformed steps, redaction and changing account scope', () async {
    final folder = app.runs..createSync(recursive: true);
    void record(String name, String project, Object argv) {
      File('${folder.path}/$name.json').writeAsStringSync(
        jsonEncode({
          'project': project,
          'recordedAt': '2026-12-18T12:15:00+02:00',
          'status': 'blocked',
          'secret': 'sensitive',
          'steps': [
            {'status': 'blocked', 'argv': argv},
          ],
        }),
      );
    }

    record('one', 'softwarefactory', ['/private/bin/python', '-m', 'unittest']);
    record('two', 'demoexpenses', ['sensitive']);
    record('corrupt', 'demoexpenses', {'name': 'bad'});
    record('list', 'demoexpenses', {});
    File('${folder.path}/truncated.json').writeAsStringSync('incomplete');
    await start();
    final List rows = (await request('snapshot'))['runs'];
    final previous = etag!;
    expect(rows, hasLength(2));
    expect(rows.map((r) => r['runId']).toSet(), hasLength(2));
    expect(
      rows.map((r) => r['recordedAt']),
      everyElement('2026-12-18 10:15:00 UTC'),
    );
    expect(
      rows.map((r) => r['steps'].single['name']),
      unorderedEquals(['check', 'unittest']),
    );
    expect(jsonEncode(rows), isNot(contains('private')));
    expect(jsonEncode(rows), isNot(contains('sensitive')));
    await request(
      'account',
      body: {
        'action': 'create',
        'name': 'viewer',
        'role': 'viewer',
        'projects': ['demoexpenses'],
        'enabled': true,
        'password': login['password'],
      },
    );
    await request('login', body: {...login, 'name': 'viewer'});
    final scoped = await request('snapshot', tag: previous);
    expect(scoped['runs'].single['project'], 'demoexpenses');
    expect(jsonEncode(scoped['runs']).contains('softwarefactory'), isFalse);
  });
  test('unreadable Docker report mount hides cached rows and recovers when access returns', () async {
    final mount = _ReportMount(app.runs..createSync(recursive: true));
    File('${mount.path}/one.json').writeAsStringSync(
      jsonEncode({
        'project': 'softwarefactory',
        'recordedAt': '2026-12-01T10:00:00+02:00',
        'head': 'a' * 40,
        'status': 'passed',
        'steps': [],
      }),
    );
    final cache = RunReportCache(mount);
    expect(await cache.read(), hasLength(1));
    mount.readable = false;
    expect(await cache.read(), isEmpty);
    expect(() => readRuns(mount), throwsA(isA<FileSystemException>()));
    mount.readable = true;
    expect(await cache.read(), hasLength(1));
  });
  test('report cache serializes loads, recovers from interrupted loads and never returns mutable rows', () async {
    final folder = app.runs..createSync(recursive: true);
    final sample = File('${folder.path}/-report.json')..writeAsStringSync('{}');
    var reads = 0;
    final cache = RunReportCache(
      folder,
      load: (_) {
        if (++reads == 1) throw const FileSystemException('Interrupted');
        return [
          {
            'steps': [
              {'name': 'test'},
            ],
            'coverage': {'percent': 95},
            'file': sample.readAsStringSync(),
          },
        ];
      },
    );
    await expectLater(cache.read(), throwsA(isA<FileSystemException>()));
    final snapshots = await Future.wait([cache.read(), cache.read()]);
    expect(reads, 2);
    expect(snapshots.first, same(snapshots.last));
    final item = snapshots.first.single;
    expect(
      () => item['steps'].single['name'] = 'Changed',
      throwsUnsupportedError,
    );
    expect(() => item['coverage']['percent'] = 0, throwsUnsupportedError);
    expect(() => item.clear(), throwsUnsupportedError);
    sample.writeAsStringSync('{"test":true}');
    expect((await cache.read()).single['file'], '{"test":true}');
    expect(reads, 3);
  });
  // cases from tests/test_dashboard.py, through the bound Shelf socket
  group('dashboard HTTP contracts', () {
    Future<String> createUser(String role) async {
      final original = cookie;
      await request(
        'account',
        body: {
          'action': 'create',
          'name': role,
          'role': role,
          'projects': ['softwarefactory'],
          'enabled': true,
          'password': login['password'],
        },
      );
      await request('login', body: {...login, 'name': role});
      final result = cookie!;
      cookie = original;
      return result;
    }

    Future<dynamic> deny(String route, Object? body, [int code = 403]) =>
        request(route, body: body, status: code);

    test('test_github_boundary', () async {
      await start();
      const key = 'softwarefactory', repo = 'jonasermert/softwarefactory';
      const target = {'project': key};
      var reads = 0;
      app.github = GitHubView(
        {
          key: {'repository': repo},
          'demobutton': {'repository': 'sample_apps/demobutton'},
        },
        [key],
        {key: 1000000001},
        reader: (repository) async {
          expect(repository, repo);
          reads++;
          return {
            'data': {
              'repository': {
                'databaseId': 1000000001,
                'nameWithOwner': repo,
                'defaultBranchRef': null,
                'pullRequests': {'nodes': []},
                'issues': {'nodes': []},
              },
            },
          };
        },
      );
      await request('github', body: target, origin: false, status: 403);
      await deny('github', {...target, 'query': 'other'}, 400);
      expect(
        (await request('github', body: {'project': 'demobutton'}))['status'],
        'disabled',
      );
      await request('snapshot');
      expect(reads, 0);
      expect((await request('github', body: target))['status'], 'ok');
      expect(reads, 1);
    });
    test('test_analytics_endpoint', () async {
      await start();
      const filters = {'unit': 'week', 'project': null};
      final result = await request('analytics', body: filters);
      expect(result['report']['timeline'], hasLength(12));
      expect(result['csv'], contains('EURMicros'));
      for (final body in [
        {'unit': 'day'},
        {...filters, 'project': '../'},
        {...filters, 'unit': 'x'},
      ]) {
        await deny('analytics', body, 400);
      }
    });
    test('test_login_required_and_logout', () async {
      await start();
      final previous = cookie;
      await request('account', body: {'action': 'logout'});
      cookie = previous;
      await deny('snapshot', null, 401);
      cookie = null;
      await deny('snapshot', null, 401);
      await deny('tasks', {}, 401);
      expect((await request('health'))['status'], 'ok');
    });
    test('test_viewer_scope', () async {
      await start();
      app.runs.createSync(recursive: true);
      for (final key in ['softwarefactory', 'demobutton']) {
        File('${app.runs.path}/$key.json').writeAsStringSync(
          jsonEncode({
            'project': key,
            'status': 'passed',
            'recordedAt': DateTime.now().toUtc().toIso8601String(),
          }),
        );
        await request('tasks', body: {'project': key, 'title': 'Test'});
      }
      cookie = await createUser('viewer');
      final result = await request('snapshot');
      for (final key in ['tasks', 'runs', 'projects']) {
        expect(result[key], hasLength(1));
      }
      await deny('tasks', card);
      await deny('account', {'action': 'create'});
      await deny('github', {'project': 'demobutton'});
      await deny('analytics', {'project': 'demobutton', 'unit': 'day'});
      final summary = await request(
        'analytics',
        body: {'project': null, 'unit': 'day'},
      );
      expect(jsonEncode(summary), isNot(contains('demobutton')));
      expect(summary['report']['total']['runs'], 1);
    });
    test('test_roles_and_task_audit', () async {
      await start();
      final admin = cookie;
      final developer = await createUser('developer');
      final operator = await createUser('operator');
      await request(
        'tasks',
        body: {'project': 'demobutton', 'title': 'Private'},
      );
      cookie = developer;
      await deny('tasks', {'id': 1, 'revision': 1, 'comment': 'x'});
      await deny('tasks', {'id': 1, 'from': 'todo', 'state': 'done'});
      await request('tasks', body: card);
      const change = {
        'id': 2,
        'revision': 1,
        'patch': {'archived': true},
      };
      await deny('tasks', change);
      cookie = operator;
      await request('tasks', body: change);
      cookie = admin;
      final row = (await request(
        'account',
        body: {'action': 'list'},
      ))['audit'].first;
      expect([row['actor'], row['action']], ['operator', 'task.archived']);
    });
    test('test_disable_and_sessions', () async {
      await start();
      final admin = cookie;
      final developer = await createUser('developer');
      cookie = developer;
      final info = await request('account', body: {'action': 'list'});
      expect(info, isNot(contains('audit')));
      expect(info['sessions'], hasLength(1));
      await deny('account', {'action': 'revoke', 'sid': 1});
      cookie = admin;
      await request(
        'account',
        body: {
          'action': 'update',
          'name': 'developer',
          'enabled': false,
          'role': 'viewer',
          'projects': [],
        },
      );
      cookie = developer;
      await deny('snapshot', null, 401);
      await deny('login', {...login, 'name': 'developer'}, 401);
    });
    test('test_profile_and_password', () async {
      await start();
      final original = cookie;
      await request('login', body: login);
      final other = cookie;
      cookie = original;
      final result = jsonEncode(
        await request(
          'account',
          body: {'action': 'profile', 'display': 'Test Name'},
        ),
      );
      expect(result, isNot(contains('verifier')));
      expect(result, isNot(contains(login['password']!)));
      expect(result, contains('Test Name'));
      await deny('account', {'action': 'update', 'name': login['name']});
      const next = 'new-test-password';
      const change = {'action': 'password', 'password': next};
      await deny('account', {...change, 'old': 'wrong'});
      await request('account', body: {...change, 'old': login['password']});
      for (final prior in [original, other]) {
        cookie = prior;
        await deny('snapshot', null, 401);
      }
      await request('login', body: {...login, 'password': next});
    });
    test('test_expiry_and_limit', () async {
      await start();
      await app.db.customStatement('UPDATE sessions SET expires=0');
      await deny('snapshot', null, 401);
      final attempt = {...login, 'password': 'incorrect'};
      for (var i = 0; i < 5; i++) {
        await deny('login', attempt, 401);
      }
      await deny('login', attempt, 429);
    });
    test('test_bootstrap_and_session_binding', () async {
      await start();
      await expectLater(
        app.access.bootstrap('second', 'another-test-password'),
        throwsFormatException,
      );
      final admin = cookie;
      await request('snapshot', sid: 'different', status: 401);
      final sid = (await request('login', body: login))['sid'];
      final second = cookie;
      cookie = admin;
      await request('account', body: {'action': 'revoke', 'sid': sid});
      cookie = second;
      await deny('snapshot', null, 401);
    });
    test('test_knowledge_scope', () async {
      await start();
      cookie = await createUser('viewer');
      const body = {
        'project': 'softwarefactory',
        'query': 'Login',
        'mode': 'hybrid',
      };
      app.shared
        ..clear()
        ..add('demobutton');
      await deny('knowledge', {...body, 'project': 'demobutton'});
      await deny('knowledge', {...body, 'path': '/tmp'}, 400);
      expect((await request('knowledge', body: body))['status'], 'disabled');
      app.shared.add('softwarefactory');
      expect((await request('knowledge', body: body))['status'], 'missing');
    });
    test('administrators switch source search on for a connected folder', () async {
      await start();
      final admin = cookie;
      final repo = Directory('${temp.path}/demobutton')..createSync();
      Future<String> git(List<String> args) => checkoutGit(repo, [
        '-c',
        'user.name=Testing',
        '-c',
        'user.email=test@example.invalid',
        ...args,
      ]);
      void write(String path, String text) => File('${repo.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      await git(['init', '-q']);
      final profile = app.board.projects['demobutton']!;
      final origin = 'https://github.com/${profile['repository']}.git';
      await git(['remote', 'add', 'origin', origin]);
      write(
        'pubspec.yaml',
        'name: ${profile['name']}\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );
      for (final path in profile['required'] as List? ?? const []) {
        if (!File('${repo.path}/$path').existsSync()) write(path, '# Demo');
      }
      if ('${profile['type']}'.endsWith('app'))
        write('lib/main.dart', 'void main() {}');
      write('README.md', '# Pairing\nThe lighthouse blinks twice.');
      write('lib/secrets.dart', 'const lighthouse = "hidden";');
      await git(['add', '.']);
      await git(['commit', '-qm', 'first']);

      const query = {
        'project': 'demobutton',
        'query': 'lighthouse',
        'mode': 'hybrid',
      };
      Future<dynamic> search() => request('knowledge', body: query);
      Future<dynamic> change(String action, {int status = 200}) => request(
        'knowledge',
        body: {'project': 'demobutton', 'action': action},
        status: status,
      );
      final index = File('${temp.path}/knowledge/demobutton.json');

      // Without a folder nothing is switched on.
      const missing = {'status': 'disabled', 'hits': [], 'issue': 'checkout'};
      expect(await search(), missing);
      expect(await change('enable'), missing);
      expect(await search(), missing);
      await change('build', status: 400);
      await change('other', status: 400);

      File('${temp.path}/web-checkouts.json')
          .writeAsStringSync(jsonEncode({'demobutton': repo.path}));
      cookie = await createUser('viewer');
      await deny('knowledge', {'project': 'demobutton', 'action': 'enable'});
      cookie = admin;
      final started = await change('enable');
      expect(started, containsPair('building', true));
      expect(started['hits'], isEmpty);
      await app.knowledge.running;
      final ready = await search();
      expect(ready['status'], 'ready');
      expect(ready.containsKey('building'), isFalse);
      expect(ready['hits'].map((h) => h['path']), ['README.md']);

      // The next look after a commit replaces the index.
      write('README.md', '# Pairing\nThe lighthouse blinks four times.');
      await git(['commit', '-qam', 'second']);
      final stale = await search();
      expect(stale['status'], 'stale');
      expect(stale['hits'], isEmpty);
      expect(stale['building'], isTrue);
      await app.knowledge.running;
      expect((await search())['hits'].single['text'], contains('four times'));

      // Many short sections still fit once documents and code are apart.
      write(
        'docs/long.md',
        List.generate(5100, (i) => '# Section $i').join('\n'),
      );
      await git(['add', '.']);
      await git(['commit', '-qm', 'long']);
      await search();
      await app.knowledge.running;
      final large = await search();
      expect(large['status'], 'ready');
      expect(large['meta']['version'], 2);

      // A failed build waits for the next commit or an administrator.
      final name = profile['name'];
      profile['name'] = 'another';
      await git(['commit', '--allow-empty', '-qm', 'third']);
      await search();
      await app.knowledge.running;
      final failed = await search();
      expect(failed['status'], 'stale');
      expect(failed['issue'], 'failed');
      expect(app.knowledge.running, isNull);
      profile['name'] = name;
      expect((await search())['issue'], 'failed');
      await change('build');
      await app.knowledge.running;
      expect((await search())['status'], 'ready');

      // A key that now belongs to another repository starts switched off.
      final repository = profile['repository'];
      profile['repository'] = 'sample_apps/another';
      expect((await search())['status'], 'disabled');
      profile['repository'] = repository;

      expect(await change('disable'), {'status': 'disabled', 'hits': []});
      expect(index.existsSync(), isFalse);
      expect((await search())['status'], 'disabled');

      // Switching off during a build leaves no copy of the sources behind.
      await change('enable');
      await change('disable');
      await app.knowledge.running;
      expect(index.existsSync(), isFalse);

      app.shared.add('demobutton');
      expect(await search(), containsPair('managed', true));
      await change('disable', status: 400);
    });
    test('test_pilot_visibility', () async {
      await start();
      final plan = File('../../campaigns/regression-pilot.yaml');
      await Pilot(app).refresh(plan, reader: (_) async => {});
      const body = {'action': 'list'};
      expect((await request('pilots', body: body))['projects'], hasLength(2));
      cookie = await createUser('viewer');
      await deny('pilots', body);
    });
    test('test_dashboard', () async {
      await start();
      final response = await (await client.getUrl(Uri.http(host, '/'))).close();
      expect(response.statusCode, 200);
      expect(await utf8.decoder.bind(response).join(), 'Dashboard');
      expect((await request('health'))['status'], 'ok');
      final data = await request('snapshot');
      expect(data['agents'], hasLength(16));
      expect([
        for (final p in data['projects']) p['key'],
      ], unorderedEquals(app.board.projects.keys));
      expect(
        app.board.projects.keys,
        containsAll(['demonested', 'demomeals', 'demobooks']),
      );
    });
    test('test_persistent_and_stale', () async {
      await start();
      await request('tasks', body: card);
      const change = {'id': 1, 'from': 'todo', 'state': 'done'};
      await request('tasks', body: change);
      await deny('tasks', change, 409);
      final db = raw.sqlite3.open(
        app.db.file.path,
        mode: raw.OpenMode.readOnly,
      );
      try {
        expect(
          db.select('SELECT state FROM tasks WHERE id=1').single['state'],
          'done',
        );
      } finally {
        db.close();
      }
    });
    test('test_boundaries', () async {
      await start();
      await request('tasks', body: card, origin: false, status: 403);
      await deny('tasks', {...card, 'project': 'other'}, 400);
      await deny('tasks', {...card, 'title': '  '}, 400);
      final response = await (await client.getUrl(
        Uri.parse('http://$host/%2e%2e/board.sqlite3'),
      )).close();
      expect(response.statusCode, 404);
      await response.drain<void>();
    });
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('80 recorded lab examples over authenticated Shelf loopback', () async {
    final baseline = File('../../tests/baseline_221.jsonl').readAsLinesSync();
    expect(baseline, hasLength(80));
    await start();
    for (final (index, line) in baseline.indexed) {
      final phase = 221 + index;
      final expected = jsonDecode(line);
      final reason = 'phase $phase · ${expected['criterion']}';
      expect(expected['phase'], phase, reason: reason);
      final body = await request(
        'overview',
        body: {
          'action': 'operations',
          'op': 'sample',
          'page': 'lab${phase - (phase - 1) % 10}',
          'ref': '$phase',
          'project': 'softwarefactory',
        },
      );
      final sample = (body['cards'] as List).singleWhere(
        (c) => c['title'] == 'Example',
      );
      final data = jsonDecode(sample['export']);
      expect(data['example'], isTrue, reason: reason);
      for (final key in ['phase', 'issue', 'result']) {
        expect(data[key], expected[key], reason: reason);
      }
      expect(sample['actions'], isEmpty, reason: reason);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
