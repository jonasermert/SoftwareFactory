import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  const project = 'softwarefactory', repo = 'jonasermert/softwarefactory';
  final token = 'a' * 64;
  const actor = {'role': 'admin', 'name': 'tester'};
  const login = {'name': 'tester', 'password': 'test password only here'};
  late Directory state;
  late Dashboard app;
  late Handler handler;
  late String cookie;
  late int now;
  late bool offline;
  Future<Response> send(
    String path, {
    String? key,
    String host = 'dashboard:8765',
    String method = 'POST',
    Map<String, String> headers = const {},
    String? body,
  }) async {
    return await handler(
      Request(
        method,
        Uri.parse('http://$host/api/$path'),
        headers: {
          'host': host,
          if (key != null) 'x-factory-automation': key,
          ...headers,
          if (body != null) ...{
            'content-type': 'application/json',
            'content-length': '${utf8.encode(body).length}',
          },
        },
        body: body,
      ),
    );
  }

  Future<RowData> panel(
    String action, {
    String? job,
    String? id,
    String? as,
    int status = 200,
  }) async {
    final response = await send(
      'automation',
      host: 'localhost:8765',
      headers: {'origin': 'http://localhost:8765', 'cookie': as ?? cookie},
      body: jsonEncode({
        'action': action,
        'project': project,
        if (job != null) 'job': job,
        if (id != null) 'id': id,
      }),
    );
    final text = await response.readAsString();
    expect(response.statusCode, status, reason: text);
    return jsonDecode(text);
  }

  Future<RowData> trigger(String job) async {
    final response = await send('n8n/$job', key: token);
    final body = await response.readAsString();
    expect(response.statusCode, 200, reason: body);
    expect(
      body,
      isNot(
        anyOf(
          contains('tester'),
          contains('private'),
          contains('sha256'),
          contains('items'),
          contains(token),
        ),
      ),
    );
    return jsonDecode(body);
  }

  setUp(() async {
    now = 0;
    offline = false;
    state = Directory.systemTemp.createTempSync('automation-');
    app = await Dashboard.open(
      Directory('../..'),
      state,
      automation: AutomationConfig(
        project: project,
        compose: true,
        digest: sha256.convert(utf8.encode(token)).toString(),
      ),
      gitHubView: GitHubView(
        {
          project: {'repository': repo},
        },
        [project],
        {project: 1000000001},
        seconds: () => now,
        reader: (_) async {
          if (offline) throw const SocketException('private');
          final issue = {
            'number': 15,
            'state': 'OPEN',
            'title': 'private',
            'updatedAt': '2026-12-23',
          };
          return {
            'data': {
              'repository': {
                'databaseId': 1000000001,
                'nameWithOwner': repo,
                'defaultBranchRef': null,
                'issues': {
                  'nodes': [
                    issue,
                    {...issue, 'number': 16, 'state': 'CLOSED'},
                  ],
                },
                'pullRequests': {
                  'nodes': [
                    for (final n in [2, 3, 4])
                      {
                        ...issue,
                        'number': n,
                        'headRefOid': 'b' * 40,
                        'reviewDecision': n == 4
                            ? 'APPROVED'
                            : 'REVIEW_REQUIRED',
                        'isDraft': n == 3,
                      },
                  ],
                },
              },
            },
          };
        },
      ),
    );
    handler = app.handler(8765);
    await app.access.bootstrap(login['name']!, login['password']!);
    final session = await app.access.login(login);
    cookie = 'factory_8765=${session.token}';
  });
  tearDown(() async {
    await app.close();
    state.deleteSync(recursive: true);
  });
  test(
    'sidecar host and digest never authorize an interactive session',
    () async {
      expect((await send('health', method: 'GET')).statusCode, 200);
      for (final request in [
        send('snapshot', method: 'GET', key: token),
        send('tasks', key: token),
        send('login', key: token),
        send('n8n/issues'),
        send('n8n/issues', key: '0' * 64),
        send('n8n/issues', key: token, method: 'GET'),
        send('n8n/issues?project=other', key: token),
        send('n8n/issues', key: token, body: '{}'),
        send('n8n/issues', key: token, host: 'remote:8765'),
        send('n8n/issues', key: token, headers: {'cookie': cookie}),
        send(
          'n8n/issues',
          key: token,
          headers: {'origin': 'http://dashboard:8765'},
        ),
        send('n8n/releasePublish', key: token),
        send('n8n/../n8n/other', key: token),
      ]) {
        expect((await request).statusCode, 403);
      }
      await panel('list', as: '', status: 401);
      await panel('run', job: 'approve', status: 400);
      expect((await panel('list'))['runs'], isEmpty);
    },
  );
  test('recent GitHub candidates are triaged without importing or merging, stale data blocked', () async {
    for (final job in ['issues', 'pulls']) {
      expect((await trigger(job))['count'], 1);
      expect((await trigger(job))['changed'], false);
    }
    expect(await app.board.graph(), isEmpty);
    expect((await panel('list'))['runs'], hasLength(2));
    now += 300;
    offline = true;
    expect((await trigger('issues'))['status'], 'blocked');
  });
  test('handoffs skip blocked tasks and duplicates, notifications persist until read', () async {
    for (final data in [
      {'agent': 'qa'},
      {'agent': 'qa', 'priority': 'critical'},
      {
        'agent': 'designer',
        'dependsOn': [1],
      },
      {'agent': ''},
    ]) {
      await app.db.write(
        () => app.board.change({
          'title': 'private',
          'project': project,
          ...data,
        }, actor),
      );
    }
    expect((await trigger('agents'))['count'], 2);
    final runs = (await panel('list'))['runs'];
    expect(runs.single['items'], [
      '#2 · qa · critical',
      '#4 · foreman · normal',
    ]);
    expect((await trigger('notifications'))['count'], 1);
    final id = (await panel('list'))['runs'].first['id'];
    await panel('read', id: id);
    expect((await trigger('notifications'))['changed'], false);
    expect((await panel('list'))['runs'].first['read'], true);
    expect(
      (await app.board.graph()).values.every((t) => t['state'] == 'todo'),
      isTrue,
    );
  });
  test('an unassigned active task occupies the default handoff slot', () async {
    for (final agent in ['', 'foreman', 'qa']) {
      await app.db.write(
        () => app.board.change({
          'project': project,
          'title': 'private',
          'agent': agent,
        }, actor),
      );
    }
    await app.db.write(
      () => app.board.change({
        'id': 1,
        'revision': 1,
        'patch': {'state': 'doing'},
      }, actor),
    );
    expect((await trigger('agents'))['count'], 1);
    expect((await panel('list'))['runs'].single['items'], ['#3 · qa · normal']);
  });

  test('missing local evidence blocks checks and publication, no synthetic success', () async {
    for (final job in ['quality', 'dependencies', 'release']) {
      expect((await trigger(job))['status'], 'blocked');
    }
    expect(app.checks.busy || app.releases.busy, isFalse);
    expect(
      (await panel('run', job: 'notifications'))['runs'].first['count'],
      3,
    );
  });
  test(
    'viewer cannot see or trigger results; repeated polls reorder one entry',
    () async {
      await app.access.account(cookie.split('=').last, null, {
        'action': 'create',
        'name': 'viewer',
        'role': 'viewer',
        'enabled': true,
        'projects': [project],
        'password': login['password'],
      });
      final viewer = await app.access.login({...login, 'name': 'viewer'});
      final auth = 'factory_8765=${viewer.token}';
      await panel('list', as: auth, status: 403);
      await panel('run', job: 'agents', as: auth, status: 403);
      await trigger('issues');
      await trigger('pulls');
      await trigger('issues');
      final rows = (await panel('list'))['runs'];
      expect(rows, hasLength(2));
      expect(rows.first['job'], 'issues');
      expect(rows.first['changed'], false);
      await app.close();
      app = await Dashboard.open(Directory('../..'), state);
      handler = app.handler(8765);
      expect((await panel('list'))['runs'], rows);
    },
  );
  test(
    'only the pinned, clean Git checkout may launch the fixed Flutter commands',
    () async {
      await app.close();
      const key = 'demoexpenses';
      final repo = Directory('${state.path}/repo')..createSync();
      Future<String> git(List<String> args) async {
        final r = await Process.run('git', ['-C', repo.path, ...args]);
        expect(r.exitCode, 0, reason: r.stderr);
        return (r.stdout as String).trim();
      }

      await git(['init', '-b', 'main']);
      await git([
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/$key.git',
      ]);
      final spec = File('${repo.path}/pubspec.yaml')
        ..writeAsStringSync(
          'name: $key\ndependencies:\n  flutter:\n    sdk: flutter\n',
        );
      await git(['add', '.']);
      await git([
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.invalid',
        'commit',
        '-m',
        'test',
      ]);
      final sha = await git(['rev-parse', 'HEAD']);
      final links = File('${state.path}/links.json')
        ..writeAsStringSync(jsonEncode({key: repo.path}));
      final calls = <String>[];
      Future<void> start(String pin) async {
        app = await Dashboard.open(
          Directory('../..'),
          state,
          webCheckoutConfig: links,
          automation: AutomationConfig(
            project: key,
            compose: true,
            commit: pin,
            digest: sha256.convert(utf8.encode(token)).toString(),
          ),
          checkFactory: (app) => _Checks(app, (dir, args, stop, log) async {
            calls.add(args.join(' '));
            if (args.first == 'pub')
              log(
                '{"packages":[{"package":"path","current":{"version":"1.0.0"},"latest":{"version":"2.0.0"}}]}',
                isError: false,
              );
            return 0;
          }),
        );
        handler = app.handler(8765);
      }

      await start('0' * 40);
      expect((await trigger('quality'))['status'], 'blocked');
      expect(calls, isEmpty);
      await app.close();
      await start(sha);
      expect((await trigger('quality'))['status'], 'ok');
      expect((await trigger('dependencies'))['count'], 1);
      expect(calls, [
        'analyze --no-pub',
        'test --no-pub --reporter expanded',
        'pub outdated --json',
      ]);
      // Read-only automation must not reuse approvals or measurements
      // from a different branch even when the file tree and SHA match.
      await app.close();
      await start('');
      expect((await trigger('quality'))['status'], 'ok');
      await git(['switch', '-c', 'other']);
      expect((await trigger('quality'))['status'], 'blocked');
      expect((await trigger('dependencies'))['status'], 'blocked');
      expect(calls, hasLength(3));
      await git(['switch', 'main']);
      await app.close();
      await start(sha);
      spec.writeAsStringSync('# dirty\n', mode: FileMode.append);
      expect((await trigger('quality'))['status'], 'blocked');
      expect(calls, hasLength(3));
    },
  );
  test(
    'a public tunnel name reaches the automation and nothing else',
    () async {
      const host = 'factory.example.com';
      expect((await send('health', method: 'GET', host: host)).statusCode, 403);
      await app.close();
      final digest = sha256.convert(utf8.encode(token)).toString();
      app = await Dashboard.open(
        Directory('../..'),
        state,
        automation: AutomationConfig.environment({
          'FACTORY_N8N_PROJECT': project,
          'FACTORY_N8N_SHA256': digest,
          'FACTORY_N8N_HOST': 'Factory.Example.com',
        }),
      );
      handler = app.handler(8765);
      expect((await send('health', method: 'GET', host: host)).statusCode, 200);
      final reply = await send('n8n/agents', key: token, host: host);
      expect(reply.statusCode, 200);
      expect(
        (jsonDecode(await reply.readAsString()) as Map).keys,
        unorderedEquals(['job', 'status', 'count', 'time', 'changed']),
      );
      for (final request in [
        send('n8n/agents', host: host),
        send('n8n/agents', key: 'b' * 64, host: host),
        send('n8n/agents', key: token, host: 'other.example.com'),
        send('n8n/agents', key: token, host: '$host:8765'),
        send('snapshot', method: 'GET', key: token, host: host),
        send('status', method: 'GET', host: host),
        send(
          'login',
          host: host,
          headers: {'origin': 'http://$host'},
          body: '{"action":"begin"}',
        ),
        send(
          'snapshot',
          method: 'GET',
          host: host,
          headers: {'cookie': cookie},
        ),
      ])
        expect((await request).statusCode, 403);
      final page = await handler(
        Request('GET', Uri.parse('http://$host/'), headers: {'host': host}),
      );
      expect(page.statusCode, 403);
      for (final value in [
        'https://factory.example.com',
        'factory.example.com/api',
        'factory.example.com:443',
        'localhost',
        '127.0.0.1',
        '*.example.com',
      ])
        expect(
          () => AutomationConfig.environment({'FACTORY_N8N_HOST': value}),
          throwsFormatException,
          reason: value,
        );
    },
  );

  test(
    'a personal project uses the server token without a signed-in person',
    () async {
      final calls = <String>[];
      Future<Object?> reader(String repository) async {
        calls.add(repository);
        return {
          'data': {
            'repository': {
              'databaseId': 9001,
              'nameWithOwner': repository,
              'defaultBranchRef': null,
              'issues': {'nodes': []},
              'pullRequests': {'nodes': []},
            },
          },
        };
      }

      for (final (allowed, status) in [(false, 'blocked'), (true, 'ok')]) {
        await app.close();
        app = await Dashboard.open(
          Directory('../..'),
          state,
          automation: AutomationConfig(
            project: 'my-app',
            compose: true,
            digest: sha256.convert(utf8.encode(token)).toString(),
            github: {if (allowed) 'my-app'},
            reader: reader,
          ),
        );
        app.board.projects['my-app'] = {
          'id': 9001,
          'name': 'my_app',
          'type': 'flutter-app',
          'repository': 'mira-dev/MyApp',
        };
        handler = app.handler(8765);
        expect((await trigger('issues'))['status'], status);
      }
      expect(calls, ['mira-dev/MyApp']);
      expect(
        AutomationConfig.environment({
          'FACTORY_N8N_PROJECT': 'my-app',
          'FACTORY_GITHUB': 'other, my-app',
        }).github,
        contains('my-app'),
      );
    },
  );

  group('connections from the dashboard', () {
    const other = 'demoexpenses', host = 'factory.example.com';
    late List<Uri> probes;
    late Future<({int status, String body})> Function(Uri, String) answer;

    Future<void> open([Map<String, String> env = const {}]) async {
      await app.close();
      final base = AutomationConfig.environment(env);
      app = await Dashboard.open(
        Directory('../..'),
        state,
        automation: AutomationConfig(
          project: base.project,
          digest: base.digest,
          host: base.host,
          commit: base.commit,
          compose: true,
          probe: (address, proof) {
            probes.add(address);
            return answer(address, proof);
          },
        ),
      );
      handler = app.handler(8765);
    }

    Future<RowData> act(
      String action, {
      String key = project,
      String? address,
      String? as,
      int status = 200,
    }) async {
      final response = await send(
        'automation',
        host: 'localhost:8765',
        headers: {'origin': 'http://localhost:8765', 'cookie': as ?? cookie},
        body: jsonEncode({
          'action': action,
          'project': key,
          if (address != null) 'host': address,
        }),
      );
      final text = await response.readAsString();
      expect(response.statusCode, status, reason: text);
      return jsonDecode(text);
    }

    Future<int> call(String key, {String from = 'dashboard:8765'}) async =>
        (await send('n8n/agents', key: key, host: from)).statusCode;

    setUp(() async {
      probes = [];
      answer = (_, _) async => throw const SocketException('offline');
      await open();
    });

    test('two projects run with separate keys that survive a restart', () async {
      expect((await act('list'))['connected'], false);
      final first = (await act('key'))['key'] as String;
      final second = (await act('key', key: other))['key'] as String;
      expect(first, matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(second, isNot(first));
      final listed = await act('list');
      expect(listed['connected'], true);
      expect(listed.containsKey('key'), false);
      expect(listed['access']['projects'], [project, other]);
      expect(listed['access'].containsKey('seen'), false);

      await open();
      expect(await call(first), 200);
      expect((await act('list'))['runs'], hasLength(1));
      expect((await act('list', key: other))['runs'], isEmpty);
      expect(await call(second), 200);
      expect((await act('list', key: other))['runs'], hasLength(1));
      expect((await act('list'))['access']['seen'], isNotEmpty);

      final file = File('${state.path}/n8n.json');
      final saved = file.readAsStringSync();
      expect(saved, isNot(contains(first)));
      expect(saved, isNot(contains(second)));
      if (!Platform.isWindows) expect(file.statSync().mode & 0x3f, 0);
      final audit = await app.db.rows(
        "SELECT action,target FROM audit WHERE action LIKE 'n8n%' ORDER BY id",
      );
      expect(audit.map((r) => r['target']), [project, other]);
      expect(jsonEncode(audit), isNot(contains(first)));
    });

    test('replacing or removing a key stops only that project', () async {
      final old = (await act('key'))['key'] as String;
      final kept = (await act('key', key: other))['key'] as String;
      expect(await call(old), 200);
      final fresh = await act('key');
      expect(fresh['access'].containsKey('seen'), false);
      expect(await call(old), 403);
      expect((await act('list'))['access']['rejected'], isNotEmpty);
      expect(await call(fresh['key'] as String), 200);
      expect((await act('list'))['access'].containsKey('rejected'), false);
      expect((await act('revoke'))['connected'], false);
      expect(await call(fresh['key'] as String), 403);
      expect(await call(kept), 200);
    });

    test('only an administrator manages keys and addresses', () async {
      await app.access.account(cookie.split('=').last, null, {
        'action': 'create',
        'name': 'viewer',
        'role': 'viewer',
        'enabled': true,
        'projects': [project],
        'password': login['password'],
      });
      final viewer = await app.access.login({...login, 'name': 'viewer'});
      final auth = 'factory_8765=${viewer.token}';
      for (final action in ['key', 'revoke', 'check'])
        await act(action, as: auth, status: 403);
      await act('address', address: host, as: auth, status: 403);
      await act('key', key: 'unknown', status: 400);
      expect(File('${state.path}/n8n.json').existsSync(), false);
    });

    test('settings of the server win and cannot be changed here', () async {
      final saved = (await act('key'))['key'] as String;
      final kept = (await act('key', key: other))['key'] as String;
      await act('address', address: 'old.example.com');
      await open({
        'FACTORY_N8N_PROJECT': project,
        'FACTORY_N8N_SHA256': sha256.convert(utf8.encode(token)).toString(),
        'FACTORY_N8N_HOST': host,
      });
      expect(await call(saved), 403);
      expect(await call(token), 200);
      expect(await call(kept), 200);
      final access = (await act('list'))['access'];
      expect(access['managed'], true);
      expect(access['hostManaged'], true);
      expect(access['address'], 'https://$host');
      await act('key', status: 409);
      await act('revoke', status: 409);
      await act('address', address: '', status: 409);
    });

    test(
      'a key does not follow a project name to another repository',
      () async {
        app.board.projects['my-app'] = {
          'id': 9001,
          'type': 'flutter-app',
          'repository': 'mira-dev/MyApp',
        };
        final key = (await act('key', key: 'my-app'))['key'] as String;
        expect(await call(key), 200);
        app.board.projects['my-app'] = {
          ...app.board.projects['my-app']!,
          'id': 9002,
        };
        expect(await call(key), 403);
        expect((await act('list', key: 'my-app'))['connected'], false);
      },
    );

    test('the public address opens the automation and is verified', () async {
      final key = (await act('key'))['key'] as String;
      expect(await call(key, from: host), 403);
      await act('check', status: 409);
      for (final bad in ['localhost', '127.0.0.1', 'a.example.com:1', 'x/y'])
        await act('address', address: bad, status: 400);
      final saved = await act(
        'address',
        address: 'https://Factory.Example.com/',
      );
      expect(saved['access']['host'], host);
      expect(await call(key, from: host), 200);
      expect(
        (await send('snapshot', method: 'GET', host: host)).statusCode,
        403,
      );
      expect((await act('check'))['check'], 'unreachable');

      // A tunnel that forwards to this server.
      Future<({int status, String body})> forward(
        Uri address,
        String proof, {
        String name = host,
      }) async {
        final reply = await handler(
          Request(
            'GET',
            address,
            headers: {'host': name, 'x-factory-probe': proof},
          ),
        );
        return (status: reply.statusCode, body: await reply.readAsString());
      }

      answer = forward;
      expect((await act('check'))['check'], 'ok');
      expect(probes.skip(1), [
        Uri.parse('https://$host/api/health'),
        Uri.parse('https://$host/'),
      ]);
      answer = (a, p) => forward(a, p, name: 'wrong.example.com');
      expect((await act('check'))['check'], 'host');
      answer = (_, _) async => (status: 200, body: '{"status":"ok"}');
      expect((await act('check'))['check'], 'other');
      answer = (a, p) =>
          a.path == '/' ? Future.value((status: 200, body: '')) : forward(a, p);
      expect((await act('check'))['check'], 'open');
      // A tunnel that rewrites the Host header opens the whole dashboard.
      answer = (a, p) => forward(a, p, name: '127.0.0.1:8765');
      expect((await act('check'))['check'], 'open');
      expect((await act('address', address: ''))['access']['host'], '');
      expect(await call(key, from: host), 403);
    });

    test('a damaged file connects nothing', () async {
      final key = (await act('key'))['key'] as String;
      File('${state.path}/n8n.json').writeAsStringSync('{"host":');
      await open();
      expect(await call(key), 403);
      expect((await act('key'))['connected'], true);
    });
  });

  test('the n8n Cloud export is inactive and carries no key', () {
    final doc = jsonDecode(
      File('../../infrastructure/n8n/cloud/factory-cloud.json')
          .readAsStringSync(),
    );
    expect(doc['active'], false);
    final nodes = (doc['nodes'] as List).cast<RowData>();
    expect(nodes.where((n) => n.containsKey('credentials')), isEmpty);
    final request = nodes.singleWhere(
      (n) => n['type'] == 'n8n-nodes-base.httpRequest',
    )['parameters'];
    expect(request['genericAuthType'], 'httpHeaderAuth');
    expect(
      request['options']['redirect']['redirect']['followRedirects'],
      false,
    );
    expect(request['options']['batching']['batch']['batchSize'], 1);
    final settings = nodes.singleWhere((n) => n['name'] == 'Your settings');
    expect(jsonEncode(settings), contains('https://factory.example.com'));
  });

  test('the n8n examples import inactive, without keys, on known routes', () {
    final files = Directory('../../infrastructure/n8n/examples')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList();
    expect(files, hasLength(4));
    const jobs = {
      'issues',
      'pulls',
      'quality',
      'dependencies',
      'release',
      'agents',
      'notifications',
    };
    for (final file in files) {
      final text = file.readAsStringSync();
      final doc = jsonDecode(text) as RowData;
      final nodes = (doc['nodes'] as List).cast<RowData>();
      final names = nodes.map((n) => n['name']).toSet();
      expect(doc['active'], false, reason: file.path);
      expect(nodes.where((n) => n.containsKey('credentials')), isEmpty);
      expect(RegExp('[0-9a-f]{64}').hasMatch(text), isFalse);
      for (final MapEntry(:key, :value)
          in (doc['connections'] as RowData).entries) {
        expect(names, contains(key));
        for (final output in value['main'] as List)
          for (final link in output as List)
            expect(names, contains(link['node']));
      }
      for (final node in nodes) {
        final params = node['parameters'] as RowData;
        // n8n only registers the short public path with an ID.
        if (node['type'] == 'n8n-nodes-base.webhook') {
          expect(node['webhookId'], isNotEmpty);
          expect(params['authentication'], 'headerAuth');
        }
        if (node['name'] == 'Ask Software Factory') {
          expect(
            params['url'],
            r'={{ $json.address }}/api/n8n/{{ $json.job }}',
          );
          expect(params['genericAuthType'], 'httpHeaderAuth');
          expect(
            params['options']['redirect']['redirect']['followRedirects'],
            false,
          );
        }
        if (node['name'] == 'Your settings') {
          final values = (params['assignments']['assignments'] as List)
              .cast<RowData>();
          for (final row in values.where((v) => v['name'] == 'jobs'))
            expect(jobs, containsAll(jsonDecode(row['value'] as String)));
        }
      }
    }
  });

  test('disabled by default and no machine listener on desktop', () async {
    await app.close();
    for (final desktop in [false, true]) {
      app = await Dashboard.open(
        Directory('../..'),
        Directory('${state.path}/$desktop'),
        desktopMode: desktop,
      );
      handler = app.handler(8765);
      expect((await send('health', method: 'GET')).statusCode, 403);
      expect(
        (await send(
          'n8n/issues',
          key: token,
          host: 'localhost:8765',
        )).statusCode,
        403,
      );
      if (!desktop) await app.close();
    }
  });
  test('all export graphs are inactive, bounded and only use the expected local endpoints', () async {
    final jobs = ['health', ...(await panel('list'))['jobs']];
    final dir = Directory('../../infrastructure/n8n/workflows');
    expect(
      dir.listSync().where((f) => f.path.endsWith('.json')),
      hasLength(jobs.length),
    );
    for (final job in jobs) {
      final doc = jsonDecode(
        File('${dir.path}/factory-$job.json').readAsStringSync(),
      );
      expect(doc['active'], false);
      final nodes = (doc['nodes'] as List).cast<RowData>();
      expect(nodes.map((n) => n['type']), [
        'n8n-nodes-base.manualTrigger',
        'n8n-nodes-base.scheduleTrigger',
        'n8n-nodes-base.httpRequest',
      ]);
      final request = nodes.last;
      expect(request.containsKey('credentials'), false);
      final params = request['parameters'];
      expect(
        params['url'],
        'http://dashboard:8765/api/${job == 'health' ? 'health' : 'n8n/$job'}',
      );
      expect(
        params['options']['redirect']['redirect']['followRedirects'],
        false,
      );
      expect(params['options']['timeout'], greaterThan(0));
      if (job != 'health') {
        expect(params['genericAuthType'], 'httpHeaderAuth');
        expect(params['method'], 'POST');
      }
      for (final trigger in nodes.take(2)) {
        expect(
          doc['connections'][trigger['name']]['main'][0][0]['node'],
          request['name'],
        );
      }
    }
  });
}

class _Checks extends FlutterChecks {
  _Checks(Dashboard app, FlutterExecutor execute)
    : super(app, execute: execute);
  @override
  bool get enabled => true;
}
