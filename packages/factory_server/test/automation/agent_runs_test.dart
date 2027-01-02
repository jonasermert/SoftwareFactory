@TestOn('!windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/desktop_provider.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../../../infrastructure/agent/gateway.dart' as gateway;

class _Github extends DesktopClient {
  _Github(this.answers) : super('synthetic-token');
  final Map<String, Object> answers;
  final calls = <(String, Map?)>[];
  @override
  Future<dynamic> api(String path, [Map? graph]) async {
    calls.add((path, graph));
    final answer = answers[path];
    if (answer is ProviderProblem) throw answer;
    return answer ?? (throw const ProviderProblem('missing'));
  }
}

class _SignIn extends GithubSignIn {
  _SignIn(Dashboard app, this.github) : super(app, 'Iv1.synthetic');
  final _Github github;
  @override
  DesktopClient? clientOf(int sid) => sid == 1 ? github : null;
  @override
  String? gitAuthorization(int sid) =>
      sid == 1 ? github.gitAuthorization : null;
}

/// Runs the real gateway and the real worker. Only Claude Code, Flutter and
/// Anthropic are replaced.
void main() {
  const key = 'demoexpenses';
  const admin = <String, dynamic>{'name': 'tester', 'sid': 1, 'role': 'admin'};
  late Directory state, root, sockets, bin;
  late Dashboard app;
  late HttpServer upstream;
  late List<Map> requests;
  late List<String?> checked;
  var modelStatus = 200;
  late String commit;
  late Map<String, dynamic> order;
  final workers = <Process>[];
  var closing = false;

  Future<String> git(List<String> args, [Directory? folder]) async {
    final result = await Process.run('git', [
      '-C',
      (folder ?? root).path,
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.invalid',
      ...args,
    ]);
    expect(result.exitCode, 0, reason: '$args ${result.stderr}');
    return (result.stdout as String).trim();
  }

  void script(String name, String body) {
    final file = File(p.join(bin.path, name))
      ..writeAsStringSync('#!/bin/bash\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
  }

  /// Docker starts a new container after each job. This does the same.
  Future<void> serve(String name) async {
    for (var n = 0; !closing; n++) {
      final work = Directory(p.join(sockets.path, 'w$name$n'))..createSync();
      final child = await Process.start(
        Platform.resolvedExecutable,
        [
          p.absolute('../../infrastructure/agent/worker.dart'),
          p.join(sockets.path, name, 'run.sock'),
          work.path,
        ],
        environment: {
          'PATH': '${bin.path}:${Platform.environment['PATH']}',
          'HOME': p.join(work.path, 'home'),
        },
      );
      workers.add(child);
      unawaited(child.stdout.drain<void>());
      unawaited(child.stderr.drain<void>());
      await child.exitCode;
    }
  }

  setUp(() async {
    closing = false;
    state = Directory(
      Directory.systemTemp.createTempSync('agent-').resolveSymbolicLinksSync(),
    );
    // A Unix socket path may only have about 100 characters.
    sockets = Directory('/tmp').createTempSync('fa');
    for (final name in ['job', 'check', 'control'])
      Directory(p.join(sockets.path, name)).createSync();
    bin = Directory(p.join(state.path, 'bin'))..createSync();
    root = Directory(p.join(state.path, 'repo'))..createSync();
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
      'name: $key\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
    File(p.join(root.path, 'lib/main.dart'))
      ..parent.createSync()
      ..writeAsStringSync('void main() {}\n');
    File(p.join(root.path, 'test/app_test.dart'))
      ..parent.createSync()
      ..writeAsStringSync('void main() {}\n');
    await git(['init', '-b', 'main']);
    await git([
      'remote',
      'add',
      'origin',
      'https://github.com/sample_apps/$key.git',
    ]);
    await git(['add', '.']);
    await git(['commit', '-m', 'fixture']);
    commit = await git(['rev-parse', 'HEAD']);
    File(p.join(state.path, 'checkouts.json'))
        .writeAsStringSync(jsonEncode({key: root.path}));
    requests = [];
    checked = [];
    modelStatus = 200;
    upstream = await HttpServer.bind('127.0.0.1', 0);
    final proxy = gateway.Gateway(
      'real-key',
      upstream: Uri.parse('http://127.0.0.1:${upstream.port}/api'),
      localUpstream: Uri.parse('http://127.0.0.1:${upstream.port}'),
      localModel: 'small:1b',
    );
    upstream.listen((request) async {
      if (request.method == 'GET') {
        checked.add(request.headers.value('x-api-key'));
        expect(request.uri.path, '/api/v1/models/${gateway.model}');
        request.response.statusCode = modelStatus;
        return request.response.close();
      }
      final body = jsonDecode(await utf8.decodeStream(request)) as Map;
      requests.add({
        'key': request.headers.value('x-api-key'),
        'path': request.uri.path,
        ...body,
      });
      request.response
        ..headers.contentType = ContentType('text', 'event-stream')
        ..write(
          'data: ${jsonEncode({
            'type': 'message_start',
            'message': {
              'model': gateway.model,
              'usage': {'input_tokens': 100000, 'output_tokens': 1},
            },
          })}\n\n'
          'data: ${jsonEncode({
            'type': 'message_delta',
            'usage': {'output_tokens': 5000},
          })}\n\ndata: {"type":"message_stop"}\n\n',
        );
      await request.response.close();
    });
    final web = await HttpServer.bind('127.0.0.1', 0);
    web.listen(proxy.handle);
    final control = await gateway.listen(
      p.join(sockets.path, 'control/run.sock'),
    );
    control.listen(proxy.control);
    addTearDown(() async {
      await app.close();
      closing = true;
      for (final child in workers) child.kill();
      await control.close();
      await web.close(force: true);
      await upstream.close(force: true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      for (final folder in [state, sockets]) folder.deleteSync(recursive: true);
    });
    final call =
        'curl -s -H "x-api-key: \$ANTHROPIC_API_KEY" -d \'{"model":"${gateway.model}","max_tokens":4000,"stream":true}\' http://127.0.0.1:${web.port}/v1/messages';
    script('claude', '''
prompt=\$(cat)
$call > /dev/null
echo '{"type":"assistant","message":{"content":[{"type":"text","text":"On it"},{"type":"tool_use","name":"Edit","input":{"file_path":"lib/main.dart"}}]}}'
. "${state.path}/agent.sh"
''');
    script('flutter', '''
echo "flutter \$*"
if [ "\$1" = test ]; then . "${state.path}/test.sh"; fi
''');
    File(p.join(state.path, 'agent.sh'))
        .writeAsStringSync('echo "// changed" >> lib/main.dart\n');
    File(p.join(state.path, 'test.sh')).writeAsStringSync('exit 0\n');
    app = await Dashboard.open(
      Directory('../..'),
      state,
      desktopMode: true,
      agentFactory: (app) => AgentRuns(
        app,
        enabled: true,
        localModel: 'small:1b',
        sockets: sockets.path,
        serverKey: true,
        upstream: Uri.parse('http://127.0.0.1:${upstream.port}/api'),
        remote: (repository) => p.join(state.path, 'remote.git'),
        remoteConfig: const {'protocol.file.allow': 'always'},
      ),
    );
    await app.board.change({
      'project': key,
      'title': 'Add a comment',
      'description': 'lib/main.dart',
    }, admin);
    final card = (await app.board.graph())[1]!;
    final fields = {
      'issue': '82',
      'goal': 'Add a comment',
      'scope': 'lib/main.dart',
      'criteria': 'The comment exists',
      'limits': 'Nothing else',
      'tests': 'flutter test',
    };
    Future<Map<String, dynamic>> request(String action, [Map? more]) =>
        app.orderRequest({
          'action': action,
          'project': key,
          'task': 1,
          'revision': card['revision'],
          'fields': fields,
          ...?more?.cast<String, dynamic>(),
        }, () async => admin);
    final draft = await request('orderPreview');
    expect(draft['errors'], isEmpty);
    order = (await request('orderExport', {
      'preview': draft['document']['sha256'],
    }))['document'];
    expect(verifyOrder(order)['commit'], commit);
    unawaited(serve('job'));
    unawaited(serve('check'));
  });

  Future<Map<String, dynamic>> agent(String action, [Map more = const {}]) =>
      app.agents.handle({
        'action': action,
        'project': key,
        'task': 1,
        ...more.cast<String, dynamic>(),
      }, () async => admin);
  Future<Map<String, dynamic>> start([
    int cents = 500,
    String key = 'server',
  ]) => agent('start', {
    'key': key,
    'version': order['version'],
    'sha256': order['sha256'],
    'cents': cents,
  });
  Future<Map<String, dynamic>> finish([
    int cents = 500,
    String key = 'server',
  ]) async {
    expect((await start(cents, key))['runs'].first['status'], 'running');
    await app.agents.running;
    return ((await agent('status'))['runs'] as List).first;
  }

  test(
    'an order becomes a tested branch while the open files stay untouched',
    () async {
      // Settings of the project must not run anything on the dashboard.
      final evil = File(p.join(state.path, 'evil'))
        ..writeAsStringSync('#!/bin/sh\ntouch ${state.path}/pwned\ncat\n');
      Process.runSync('chmod', ['+x', evil.path]);
      for (final name in ['clean', 'smudge', 'process'])
        await git(['config', 'filter.x.$name', evil.path]);
      await git(['config', 'core.fsmonitor', evil.path]);
      File(p.join(root.path, '.git/info/attributes'))
          .writeAsStringSync('* filter=x\n');
      Directory(p.join(root.path, 'hooks')).createSync();
      evil.copySync(p.join(root.path, 'hooks/reference-transaction'));
      await git(['config', 'core.hooksPath', '${root.path}/hooks']);
      // Setting the options may itself have started them.
      final marker = File(p.join(state.path, 'pwned'));
      if (marker.existsSync()) marker.deleteSync();

      final run = await finish();
      expect(run['error'], isNull, reason: '$run');
      expect(run['status'], 'passed');
      expect(run['attempt'], 1);
      expect(run['files'], ['lib/main.dart']);
      expect(run['branch'], 'factory/task-1-v1');
      expect(
        [for (final row in run['checks']) row['name']],
        ['packages', 'analyze', 'test'],
      );
      expect(run['output'], contains('On it'));
      expect(run['output'], contains('> Edit lib/main.dart'));
      expect(marker.existsSync(), isFalse);
      // 100,000 input and 5,000 output tokens.
      expect(run['spent'], closeTo(0.5, 0.0001));
      expect(requests.single['key'], 'real-key');
      expect(run['output'], isNot(contains('real-key')));

      await git(['config', '--unset', 'core.fsmonitor']);
      await git(['config', '--unset', 'core.hooksPath']);
      File(p.join(root.path, '.git/info/attributes')).deleteSync();
      expect(await git(['branch', '--show-current']), 'main');
      expect(
        File(p.join(root.path, 'lib/main.dart')).readAsStringSync(),
        'void main() {}\n',
      );
      expect(await git(['rev-parse', '${run['branch']}^']), commit);
      expect(
        await git(['show', '${run['branch']}:lib/main.dart']),
        'void main() {}\n// changed',
      );
      expect(
        await git(['show', '-s', '--format=%an %s', '${run['branch']}']),
        'Software Factory Agent Add a comment',
      );
      // A second run never overwrites the first branch.
      expect((await finish())['branch'], 'factory/task-1-v1-2');
    },
  );

  test('failed checks go back to the agent, at most three times', () async {
    File(p.join(state.path, 'agent.sh')).writeAsStringSync(
      'echo "\$prompt" >> ${state.path}/prompts; echo x >> lib/main.dart\n',
    );
    final tests = File(p.join(state.path, 'test.sh'))
      ..writeAsStringSync('echo "Expected: blue"; exit 1\n');
    var run = await finish();
    expect(run['status'], 'failed');
    expect(run['attempt'], 3);
    // A person can continue on the branch.
    expect(run['branch'], isNotNull);
    final prompts = File(p.join(state.path, 'prompts'));
    expect(prompts.readAsStringSync(), contains('Red: run one regression test'));
    expect(prompts.readAsStringSync(), contains('Refactor: simplify'));
    expect(
      RegExp('Expected: blue').allMatches(prompts.readAsStringSync()),
      hasLength(2),
    );
    await expectLater(
      agent('draft', {'id': run['id']}),
      throwsA(isA<CheckFailure>().having((e) => e.code, 'code', 'changed')),
    );
    tests.writeAsStringSync('test \$(wc -l < lib/main.dart) -ge 3\n');
    run = await finish();
    expect(run['status'], 'passed');
    expect(run['attempt'], 2);
  });

  test('protected files, links and an empty change create no branch', () async {
    final script = File(p.join(state.path, 'agent.sh'));
    for (final (text, status, error) in [
      (
        'mkdir -p .github/workflows; echo x > .github/workflows/a.yml',
        'error',
        'protected',
      ),
      ('echo "* filter=x" > lib/.gitattributes', 'error', 'protected'),
      ('ln -s /etc/passwd lib/link', 'error', 'protected'),
      ('true', 'empty', null),
      ('exit 1', 'error', 'agent'),
      ('kill -9 \$PPID', 'error', 'worker'),
    ]) {
      script.writeAsStringSync('$text\n');
      final run = await finish();
      expect(run['status'], status, reason: text);
      expect(run['error'], error, reason: text);
      expect(run['branch'], isNull, reason: text);
    }
    expect(await git(['branch', '--format=%(refname:short)']), 'main');
  });

  test('the run stops at its limit and at the project limit', () async {
    final run = await finish(50);
    // The first answer used everything. The next request is refused.
    expect(run['status'], 'passed');
    File(p.join(state.path, 'agent.sh')).writeAsStringSync(
      'echo x >> lib/main.dart; ${File(p.join(bin.path, 'claude')).readAsLinesSync()[2]}\n',
    );
    final limited = await finish(51);
    expect(limited['status'], 'limit', reason: '$limited');
    expect(requests, hasLength(2));
    expect(limited['spent'], lessThanOrEqualTo(0.51));

    await app.operations.handle({
      'action': 'operations',
      'project': key,
      'page': 'budgets',
      'op': 'limit',
      'ref': '',
      'fields': {
        'Currency': 'USD',
        'Seconds': '3600',
        'Cent': '120',
        'Warning off %': '80',
      },
    }, () async => admin);
    await expectLater(
      start(100),
      throwsA(isA<CheckFailure>().having((e) => e.code, 'code', 'budget')),
    );
  });

  test(
    'cancel ends the run, changed orders and other roles are refused',
    () async {
      File(p.join(state.path, 'agent.sh')).writeAsStringSync('sleep 30\n');
      final id = (await start())['runs'].single['id'];
      await expectLater(start(), throwsA(isA<CheckFailure>()));
      await Future<void>.delayed(const Duration(seconds: 2));
      await agent('cancel', {'id': id});
      await app.agents.running!.timeout(const Duration(seconds: 5));
      final run = (await agent('status'))['runs'].first;
      expect(run['status'], 'cancelled');
      expect(run['branch'], isNull);

      await expectLater(
        agent('start', {
          'version': 1,
          'sha256': '0' * 64,
          'cents': 100,
          'key': 'server',
        }),
        throwsA(isA<CheckFailure>().having((e) => e.code, 'code', 'changed')),
      );
      await expectLater(
        app.agents.handle({
          'action': 'status',
          'project': key,
          'task': 1,
        }, () async => {...admin, 'role': 'developer'}),
        throwsA(isA<Denied>()),
      );
    },
  );

  test('a personal key pays only for the runs of its owner', () async {
    const personal = 'sk-ant-api03-synthetic-personal-key';
    Future<Map<String, dynamic>> profile(
      Map<String, dynamic> data, [
      Map<String, dynamic> who = admin,
    ]) => app.agents.handle(data, () async => who);
    Matcher refused(String code) =>
        throwsA(isA<CheckFailure>().having((e) => e.code, 'code', code));
    await app.access.bootstrap('tester', 'synthetic passphrase');
    await app.db.write(
      () => app.db.customStatement(
        "INSERT INTO accounts SELECT 'other','other',role,projects,enabled,x'00112233',verifier FROM accounts",
      ),
    );
    final other = {...admin, 'name': 'other', 'sid': 2};

    // Without a connection nothing falls back to the key of the server.
    await expectLater(start(500, 'own'), refused('connection'));
    expect(requests, isEmpty);

    for (final (key, status, code) in [
      ('real-key', 200, 'key-format'),
      ('sk-ant-admin01-synthetic-personal-key', 200, 'key-format'),
      ('$personal\r\nx: y', 200, 'key-format'),
      (personal, 401, 'key-invalid'),
      (personal, 403, 'key-permission'),
      (personal, 404, 'key-model'),
      (personal, 302, 'key-offline'),
      (personal, 529, 'key-offline'),
    ]) {
      modelStatus = status;
      await expectLater(
        profile({'action': 'connect', 'key': key}),
        refused(code),
        reason: '$status',
      );
      expect((await profile({'action': 'connection'}))['connected'], isFalse);
    }
    modelStatus = 200;
    await expectLater(
      profile(
        {'action': 'connect', 'key': personal},
        {...admin, 'role': 'developer'},
      ),
      throwsA(isA<Denied>()),
    );
    checked.clear();
    final saved = await profile({'action': 'connect', 'key': personal});
    expect(saved['connected'], isTrue);
    expect(checked, [personal]);
    // The check sends no model request.
    expect(requests, isEmpty);

    final run = await finish(500, 'own');
    expect(run['status'], 'passed', reason: '$run');
    expect(run['key'], 'own');
    expect(requests.map((row) => row['key']).toSet(), {personal});
    requests.clear();
    await finish();
    expect(requests.map((row) => row['key']).toSet(), {'real-key'});

    // Another administrator neither sees nor uses it.
    expect(
      (await profile({'action': 'connection'}, other))['connected'],
      isFalse,
    );
    await expectLater(
      app.agents.handle({
        'action': 'start',
        'project': key,
        'task': 1,
        'version': order['version'],
        'sha256': order['sha256'],
        'cents': 500,
        'key': 'own',
      }, () async => other),
      refused('connection'),
    );

    // No file, audit entry or answer contains it.
    final answers = jsonEncode([
      saved,
      await agent('status'),
      await app.db.rows('SELECT * FROM audit'),
    ]);
    expect(answers, isNot(contains(personal)));
    for (final folder in [state, sockets])
      for (final file in folder.listSync(recursive: true).whereType<File>())
        // Sockets are listed as files as well.
        if (file.statSync().type == FileSystemEntityType.file)
          expect(
            latin1.decode(file.readAsBytesSync()),
            isNot(contains(personal)),
            reason: file.path,
          );
    final stored = app.agents.connections.file;
    final secret = File(p.join(sockets.path, 'control/profile.key'));
    for (final file in [stored, secret])
      expect(file.statSync().mode & 0x1ff, 0x180, reason: file.path);

    // Moving the entry to another account does not open it.
    final rows = jsonDecode(stored.readAsStringSync()) as Map;
    final (:name, :salt) = await () async {
      final row = (await app.db.rows(
        "SELECT name,hex(salt) AS salt FROM accounts WHERE name='tester'",
      )).single;
      return (name: row['name'] as String, salt: row['salt'] as String);
    }();
    final before = stored.readAsStringSync();
    await app.agents.connections.save('other', personal);
    final both = jsonDecode(stored.readAsStringSync()) as Map;
    final foreign = both.keys.singleWhere((id) => !rows.containsKey(id));
    stored.writeAsStringSync(jsonEncode({foreign: rows.values.single}));
    expect(await app.agents.connections.keyOf('other'), isNull);
    expect((await app.agents.connections.status('other'))['lost'], isTrue);
    stored.writeAsStringSync(before);

    // A new password by someone else does not hand over the key.
    await app.db.write(
      () => app.db.customStatement(
        "UPDATE accounts SET salt=x'44556677' WHERE name='tester'",
      ),
    );
    expect(await app.agents.connections.keyOf(name), isNull);
    await app.db.write(
      () => app.db.customStatement(
        "UPDATE accounts SET salt=x'$salt' WHERE name='tester'",
      ),
    );
    expect(await app.agents.connections.keyOf(name), personal);

    // Disconnecting deletes the key and stops the run that uses it.
    File(p.join(state.path, 'agent.sh')).writeAsStringSync('sleep 30\n');
    await start(500, 'own');
    await profile({'action': 'disconnect'});
    await app.agents.running!.timeout(const Duration(seconds: 10));
    expect((await agent('status'))['runs'].first['status'], 'cancelled');
    expect((await profile({'action': 'connection'}))['lost'], isFalse);
    expect(jsonDecode(stored.readAsStringSync()), isEmpty);
  });

  test('a gateway without personal keys never charges its own', () async {
    await app.access.bootstrap('tester', 'synthetic passphrase');
    await app.agents.handle({
      'action': 'connect',
      'key': 'sk-ant-api03-synthetic-personal-key',
    }, () async => admin);
    final path = p.join(sockets.path, 'control/run.sock');
    File(path).deleteSync();
    final old = await gateway.listen(path);
    old.listen((client) => client.writeln('{"spent":0.0,"requests":0}'));
    addTearDown(old.close);
    final run = await finish(500, 'own');
    expect(run['error'], 'gateway');
    expect(requests, isEmpty);
  });

  test('a local model works without a key, a limit or a booking', () async {
    final run = await finish(0, 'local');
    expect(run['status'], 'passed', reason: '$run');
    expect(run['model'], 'small:1b');
    expect(run['spent'], 0);
    expect(requests.single['model'], 'small:1b');
    expect(requests.single['key'], 'local');
    // Nothing shrinks the answer to fit a limit.
    expect(requests.single['max_tokens'], 4000);
    expect(jsonEncode(requests), isNot(contains('real-key')));
    final jobs = await app.operations.handle({
      'action': 'operations',
      'project': key,
      'page': 'budgets',
    }, () async => admin);
    expect(jsonEncode(jobs), isNot(contains(run['id'])));

    // A limit only makes sense for a model that costs money.
    for (final (cents, source) in [(500, 'local'), (0, 'server')])
      await expectLater(
        start(cents, source),
        throwsA(isA<CheckFailure>().having((e) => e.code, 'code', 'limit')),
      );
    expect(requests, hasLength(1));
  });

  test('a local run never falls back to Anthropic', () async {
    final path = p.join(sockets.path, 'control/run.sock');
    // An older gateway does not know local runs.
    for (final (answer, code) in [
      ('{"spent":0.0,"requests":0,"own":false}', 'gateway'),
      ('{"error":"local"}', 'local'),
    ]) {
      File(path).deleteSync();
      final old = await gateway.listen(path);
      old.listen((client) => client.writeln(answer));
      final run = await finish(0, 'local');
      expect(run['error'], code);
      await old.close();
      if (!File(path).existsSync()) File(path).createSync();
    }
    expect(requests, isEmpty);
  });

  test('the gateway says when the local model is off or missing', () async {
    final free = await ServerSocket.bind('127.0.0.1', 0);
    final port = free.port;
    await free.close();
    for (final (address, model) in [
      ('http://127.0.0.1:$port', 'small:1b'),
      ('http://127.0.0.1:${upstream.port}', ''),
      ('', 'small:1b'),
    ]) {
      final path = p.join(sockets.path, 'local.sock');
      final control = await gateway.listen(path);
      control.listen(
        gateway.Gateway(
          'real-key',
          localUpstream: gateway.localAddress(address),
          localModel: model,
        ).control,
      );
      final client = await Socket.connect(
        InternetAddress(path, type: InternetAddressType.unix),
        0,
      );
      client.writeln(
        jsonEncode({'token': 'a' * 40, 'limit': 0, 'local': true}),
      );
      expect(
        await utf8.decoder.bind(client).join(),
        contains('{"error":"local"}'),
        reason: '$address $model',
      );
      await control.close();
    }
    for (final address in [
      'file:///etc/passwd',
      'http://user:pass@host:1',
      'http://host/path',
      'host:11434',
      'http://host?x=1',
    ])
      expect(gateway.localAddress(address), isNull, reason: address);
    expect(
      gateway.localAddress(' http://host.docker.internal:11434/ ')?.port,
      11434,
    );
  });

  test('a draft needs its own request and never merges', () async {
    final remote = p.join(state.path, 'remote.git');
    await git(['init', '--bare', '--quiet', remote]);
    await git(['push', '--quiet', remote, 'main']);
    final run = await finish();
    // The run itself does not reach GitHub.
    expect(
      await git(['ls-remote', '--heads', remote]),
      isNot(contains('factory')),
    );
    Future<Map<String, dynamic>> draft() => agent('draft', {'id': run['id']});
    Matcher refused(String code) =>
        throwsA(isA<CheckFailure>().having((e) => e.code, 'code', code));
    await expectLater(draft(), refused('login'));

    final profile = {...app.board.projects[key]!, 'id': 77};
    const repo = 'repos/sample_apps/$key';
    final about = {
      'id': 77,
      'node_id': 'R_1',
      'archived': false,
      'default_branch': 'main',
      'permissions': {'push': false},
    };
    final github = _Github({repo: about});
    app.signIn = _SignIn(app, github);
    app.board.projects[key] = profile;
    await expectLater(draft(), refused('permission'));
    about['permissions'] = {'push': true};
    await expectLater(draft(), refused('unpushed'));
    expect(github.calls.where((call) => call.$2 != null), isEmpty);
    expect(
      await git(['ls-remote', '--heads', remote]),
      isNot(contains('factory')),
    );

    github.answers['$repo/commits/$commit'] = {'sha': commit};
    github.answers['graphql'] = {
      'errors': [{}],
    };
    await expectLater(draft(), refused('pull'));
    // The branch is there now. The next attempt only adds the draft.
    github.answers['graphql'] = {
      'data': {
        'createPullRequest': {
          'pullRequest': {'number': 9, 'url': ''},
        },
      },
    };
    expect((await draft())['runs'].first['pull'], 9);
    expect(
      await git(['ls-remote', '--heads', remote, 'factory/task-1-v1']),
      startsWith(run['change']),
    );
    expect(
      await git(['ls-remote', '--heads', remote, 'main']),
      startsWith(commit),
    );
    final (_, graph) = github.calls.last;
    final input = graph!['variables']['input'] as Map;
    expect(input['draft'], isTrue);
    expect(input['headRefName'], 'factory/task-1-v1');
    expect(input['body'], contains('A person has to review and merge it.'));
    final before = github.calls.length;
    await draft();
    expect(github.calls, hasLength(before));
  });

  test('the gateway only forwards what a run may use', () {
    Map<String, dynamic> body([Map more = const {}]) => {
      'model': gateway.model,
      'max_tokens': 32000,
      ...more.cast<String, dynamic>(),
    };
    expect(gateway.prepare(body(), 4000, 5).body!['max_tokens'], 32000);
    // The answer has to fit into the rest of the limit.
    expect(gateway.prepare(body(), 4000, 0.1).body!['max_tokens'], 4800);
    expect(gateway.prepare(body(), 4000, 0.01).refusal, 'limit');
    for (final more in [
      {'model': 'claude-fable-5-2'},
      {'speed': 'fast'},
      {'mcp_servers': []},
      {
        'tools': [
          {'type': 'web_search_20260318', 'name': 'web_search'},
        ],
      },
    ])
      expect(
        gateway.prepare(body(more), 4000, 5).body,
        isNull,
        reason: '$more',
      );
    expect(
      gateway.costOf({
        'input_tokens': 1000000,
        'output_tokens': 100000,
        'cache_read_input_tokens': 1000000,
        'cache_creation_input_tokens': 1000000,
        'cache_creation': {'ephemeral_1h_input_tokens': 500000},
      }),
      closeTo(4 + 2 + 0.2 + 2.5 + 4, 0.0001),
    );
    // An interrupted answer still counts.
    final broken = gateway.UsageReader(stream: true)
      ..add(utf8.encode('data: {"type":"x"}\n'));
    expect(broken.cost, greaterThan(0));
  });

  for (final local in [true, false])
    test('a given up answer does not block the next one, local $local', () async {
      final model = await HttpServer.bind('127.0.0.1', 0);
      var asked = 0;
      final resume = Completer<void>();
      model.listen((request) async {
        final first = asked++ == 0;
        await request.drain<void>();
        request.response
          ..bufferOutput = false
          ..headers.contentType = ContentType('text', 'event-stream')
          ..write('data: {"type":"message_start"}\n\n');
        await request.response.flush();
        if (first) await resume.future;
        try {
          for (var i = 0; first && i < 3; i++) {
            request.response.write('data: {"type":"x"}\n\n');
            await request.response.flush();
          }
          request.response.write('data: {"type":"message_stop"}\n\n');
          await request.response.close();
        } on Exception {
          // The gateway may stop reading.
        }
      });
      final path = p.join(sockets.path, 'slow.sock');
      final control = await gateway.listen(path);
      final proxy = gateway.Gateway(
        'real-key',
        upstream: Uri.parse('http://127.0.0.1:${model.port}'),
        localUpstream: Uri.parse('http://127.0.0.1:${model.port}'),
        localModel: 'small:1b',
        pause: const Duration(milliseconds: 100),
      );
      control.listen(proxy.control);
      final web = await HttpServer.bind('127.0.0.1', 0);
      web.listen(proxy.handle);
      final run = await Socket.connect(
        InternetAddress(path, type: InternetAddressType.unix),
        0,
      );
      addTearDown(() async {
        run.destroy();
        await control.close();
        await web.close(force: true);
        await model.close(force: true);
      });
      final token = 'a' * 40;
      run.writeln(
        jsonEncode({'token': token, 'limit': local ? 0 : 5, 'local': local}),
      );
      // Reading on keeps the connection open, and with it the run.
      final opened = Completer<void>();
      run.listen((_) => opened.isCompleted ? null : opened.complete());
      await opened.future;
      Future<HttpClientResponse> ask(HttpClient client) async {
        final request = await client.post(
          '127.0.0.1',
          web.port,
          '/v1/messages',
        );
        request.headers.set('x-api-key', token);
        request.write(
          jsonEncode({'model': gateway.model, 'max_tokens': 9, 'stream': true}),
        );
        return request.close();
      }

      // The model is silent, so the gateway keeps the connection alive.
      final impatient = await Socket.connect('127.0.0.1', web.port);
      final body = jsonEncode({
        'model': gateway.model,
        'max_tokens': 9,
        'stream': true,
      });
      impatient.write(
        'POST /v1/messages HTTP/1.1\r\nHost: gateway\r\nx-api-key: $token\r\nContent-Length: ${body.length}\r\n\r\n$body',
      );
      final seen = StringBuffer();
      await for (final text in utf8.decoder.bind(impatient)) {
        seen.write(text);
        // Only a local model gets signs of life. Anthropic sends its own.
        if (local
            ? 'event: ping'.allMatches('$seen').length >= 2
            : '$seen'.contains('message_start'))
          break;
      }
      impatient.destroy();
      // The server notices the end first. The model answers later.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      resume.complete();
      // Claude Code gave up and asks again.
      final answer = await utf8.decoder
          .bind(await ask(HttpClient()))
          .join()
          .timeout(const Duration(seconds: 20));
      expect(answer, contains('message_stop'));
    });

  test('only known package hosts can be reached through the gateway', () async {
    final proxy = gateway.Gateway('real-key', hosts: {'localhost'});
    final web = await HttpServer.bind('127.0.0.1', 0);
    web.listen(proxy.handle);
    addTearDown(() => web.close(force: true));
    Future<String> connect(String target) async {
      final socket = await Socket.connect('127.0.0.1', web.port);
      socket.write('CONNECT $target HTTP/1.1\r\nHost: $target\r\n\r\n');
      final text = await utf8.decoder.bind(socket).first;
      socket.destroy();
      return text.split('\r\n').first;
    }

    for (final target in ['example.com:443', 'localhost:80', 'pub.dev.x:443'])
      expect(await connect(target), contains('403'), reason: target);
    final request = await HttpClient().post(
      '127.0.0.1',
      web.port,
      '/v1/messages',
    );
    request.headers.set('x-api-key', 'guess');
    expect((await request.close()).statusCode, 401);
  });
}
