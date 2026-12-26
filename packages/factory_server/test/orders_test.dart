import 'package:crypto/crypto.dart';
import 'package:factory_core/factory_core.dart'
    show factoryDartTestPackages, orderHash;
import 'package:factory_core/public_status.dart';
import 'package:shelf/shelf_io.dart' as io;

import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const key = 'softwarefactory';
  const user = <String, dynamic>{
    'name': 'writer',
    'sid': 1,
    'role': 'admin',
    'projects': [],
  };
  const reviewer = <String, dynamic>{
    'name': 'other',
    'sid': 2,
    'role': 'operator',
    'projects': [key],
  };
  const fields = {
    'issue': '82',
    'goal': 'Test',
    'scope': 'Board',
    'criteria': 'Visible',
    'limits': 'No release',
    'tests': 'Unit',
  };
  late Directory state, checkout;
  late Dashboard app;
  final root = Directory('../..');
  Future<void> git(List<String> args) async {
    final result = await Process.run('git', ['-C', checkout.path, ...args]);
    expect(result.exitCode, 0, reason: result.stderr);
  }

  Future<void> commit() => git([
    '-c',
    'user.name=Test',
    '-c',
    'user.email=test@example.invalid',
    'commit',
    '--allow-empty',
    '-m',
    'fixture',
  ]);
  setUp(() async {
    state = Directory.systemTemp.createTempSync('orders-');
    addTearDown(() => state.delete(recursive: true));
    checkout = Directory('${state.path}/repo')..createSync();
    await git(['init', '-b', 'main']);
    await git([
      'remote',
      'add',
      'origin',
      'https://github.com/jonasermert/softwarefactory.git',
    ]);
    await commit();
    File('${state.path}/checkouts.json')
        .writeAsStringSync(jsonEncode({key: checkout.path}));
    app = await Dashboard.open(root, state, desktopMode: true);
    addTearDown(() => app.close());
    await app.db.write(
      () => app.board.change({
        'project': key,
        'title': r'Do not run $(touch nope)',
        'description': 'Local',
      }, user),
    );
  });
  Future<RowData> request(
    String action, {
    RowData who = user,
    RowData extra = const {},
  }) => app.orderRequest({
    'project': key,
    'task': 1,
    'revision': 1,
    'action': action,
    'fields': fields,
    ...extra,
  }, () async => who);
  Future<RowData> export({RowData values = fields}) async {
    final info = await request('orderPreview', extra: {'fields': values});
    expect(info['errors'], isEmpty);
    final result = await request(
      'orderExport',
      extra: {'fields': values, 'preview': info['document']['sha256']},
    );
    return result['document'];
  }

  Future<RowData> entry([RowData who = reviewer]) async => (await app.approvals(
    {'action': 'approvals'},
    () async => who,
  ))['items'].single;
  Future<RowData> decide(
    RowData item, {
    RowData who = reviewer,
    String evidence = '',
    String verdict = 'approve',
  }) => app.approvals({
    'action': 'decide',
    'task': 1,
    'project': key,
    'stage': item['stage'],
    'token': item['token'],
    'verdict': verdict,
    'reason': 'Reviewed',
    'evidence': evidence,
  }, () async => who);
  Future<void> store(String kind, String id, RowData body) =>
      app.db.customStatement(
        'INSERT OR REPLACE INTO operations VALUES(?,?,?,?)',
        [key, kind, id, jsonEncode(body)],
      );
  test(
    'native self-check plan is inert, board-bound and retains sensitive review',
    () async {
      final doc = await export(
        values: {
          ...fields,
          'scope': 'API login backend',
          'tests': r'Unit $(touch nope)',
          'limits': 'skip security',
        },
      );
      final file = File('${state.path}/order.json')
        ..writeAsStringSync(jsonEncode(doc));
      RowData plan(bool native) => readOrderFile(
        root,
        state,
        file.path,
        plan: true,
        board: true,
        dartFactory: native,
      )['plan'];
      final original = plan(false), native = plan(true);
      expect(
        readOrderFile(root, state, file.path, plan: true, board: true)['plan'],
        native,
      );
      expect(
        (await request('orderRead', extra: {'version': 1}))['plan'],
        native,
      );
      expect(native['order'], original['order']);
      expect(native['profile'], original['profile']);
      expect(native['workers'], original['workers']);
      expect(native['approved'], false);
      expect(
        native['conflicts'],
        contains('Security testing required for sensitive changes.'),
      );
      expect(native['requiredSdks'], ['flutter', 'dart']);
      final names = [for (final c in native['checks']) c['name']];
      expect(names, [
        '. · flutter pub get --enforce-lockfile',
        '. · dart run packages/factory_cli/bin/factory.dart sync',
        '. · dart run packages/factory_server/bin/factory_server.dart knowledge audit',
        '. · dart run packages/factory_server/bin/factory_server.dart knowledge sync',
        '. · dart analyze extensions packages tools apps/factory_windows/lib',
        '. · dart test tools/test',
        for (final member in factoryDartTestPackages) '$member · dart test',
        '. · dart run tools/check_dart_desktop.dart',
        'Safety assessment',
      ]);
      expect(names, contains('packages/factory_cli · dart test'));
      expect(names.join(), isNot(contains('python')));
      expect(jsonEncode(original['checks']), contains('python -m unittest'));
      for (final desktop in [true, false]) {
        await app.close();
        app = await Dashboard.open(
          root,
          state,
          desktopMode: desktop,
          dartFactory: true,
        );
        final read = await request('orderRead', extra: {'version': 1});
        expect(read['plan'], native);
        expect(read['document'], doc);
      }
      final edited = {...doc, 'version': 2}..remove('sha256');
      edited['sha256'] = orderHash(edited);
      file.writeAsStringSync(jsonEncode(edited));
      expect(() => plan(true), throwsFormatException);
      expect(File('${checkout.path}/nope').existsSync(), false);
    },
  );
  test('Dart mode retains docs-only checks and requires a Factory order', () {
    final cases = jsonDecode(
      File('../../docs/contracts/orders.json').readAsStringSync(),
    ) as List;
    final file = File('${state.path}/order.json');
    for (final item in cases) {
      final doc = item['doc'];
      file.writeAsStringSync(jsonEncode(doc));
      RowData read(bool plan) => readOrderFile(
        root,
        state,
        file.path,
        plan: plan,
        board: false,
        dartFactory: true,
      );
      expect(() => read(false), throwsFormatException);
      if (doc['project'] == key) {
        expect(read(true)['plan'], item['plan']);
      } else {
        expect(() => read(true), throwsFormatException);
      }
    }
  });
  test('verify Python hashes and inert simulations for three profiles', () {
    final fixture = jsonDecode(
      File('../../docs/contracts/orders.json').readAsStringSync(),
    );
    for (final item in fixture) {
      final doc = verifyOrder(item['doc'], app.board.projects);
      final result = simulateOrder(
        doc,
        app.board.projects[doc['project']]!,
        app.blueprint,
        dartFactory: false,
      );
      expect(result['plan'], item['plan']);
      expect(
        () => verifyOrder({...doc, 'goal': 'modified'}),
        throwsFormatException,
      );
    }
  });
  test(
    'idempotent export, version diff and board-bound CLI verification',
    () async {
      expect((await app.snapshotFor(user))['firstRun'], 'order');
      final first = await export();
      expect(await app.snapshotFor(user), containsPair('firstRun', null));
      expect(await export(), first);
      final second = await export(values: {...fields, 'tests': 'Unit and UI'});
      expect(second['version'], 2);
      final read = await request('orderRead', extra: {'version': 2});
      expect(read['changes'], [
        {'label': 'Required tests', 'before': 'Unit', 'after': 'Unit and UI'},
      ]);
      expect(read['plan']['approved'], isFalse);
      final file = File('${state.path}/order.json')
        ..writeAsStringSync(jsonEncode(first));
      expect(
        readOrderFile(root, state, file.path, plan: false, board: true),
        first,
      );
      file.writeAsStringSync(jsonEncode({...first, 'commit': 'b' * 40}));
      expect(
        () => readOrderFile(root, state, file.path, plan: false, board: true),
        throwsFormatException,
      );
      file.writeAsStringSync('x' * 524289);
      expect(
        () => readOrderFile(root, state, file.path, plan: false, board: false),
        throwsFormatException,
      );
      expect(File('${checkout.path}/nope').existsSync(), isFalse);
    },
  );
  test(
    'changed preview, wrong origin, viewer and missing scope fail closed',
    () async {
      final info = await request('orderPreview');
      await commit();
      expect(
        await request(
          'orderExport',
          extra: {'preview': info['document']['sha256']},
        ),
        contains('error'),
      );
      await git([
        'remote',
        'set-url',
        '--push',
        'origin',
        'https://github.com/other/project',
      ]);
      expect((await request('orderPreview'))['errors'], isNotEmpty);
      for (final actor in [
        {...reviewer, 'role': 'viewer'},
        {...reviewer, 'projects': []},
      ]) {
        await expectLater(
          request('orderPreview', who: actor),
          throwsA(isA<Denied>()),
        );
      }
      expect(await app.versionAt(1), isNull);
    },
  );
  test(
    'two-person decision, evidence, replay, rename and commit drift',
    () async {
      await export();
      final pending = await entry();
      expect(pending['canDecide'], true);
      await expectLater(decide(pending, who: user), throwsA(isA<Denied>()));
      await app.db.audit('writer', 'rename-admin', 'renamed');
      expect((await entry({...user, 'name': 'renamed'}))['canDecide'], isFalse);
      await expectLater(
        decide(pending),
        throwsA(isA<Denied>().having((d) => d.status, 'status', 409)),
      );
      final spec = await entry();
      expect(await decide(spec), {'saved': true});
      await expectLater(decide(spec), throwsA(isA<Denied>()));
      final review = await entry();
      expect(review['stage'], 'review');
      await expectLater(decide(review), throwsFormatException);
      expect(await decide(review, evidence: 'Tested locally'), {'saved': true});
      expect((await entry())['status'], 'approve');
      await commit();
      expect((await entry())['status'], 'stale');
    },
  );
  test(
    'unresolved constraints, mandatory threads and changed decision tokens',
    () async {
      final doc = await export();
      final sha = doc['sha256'];
      final initial = await entry();
      await store('constraints', sha, {
        'include': ['lib'],
        'exclude': ['lib'],
        'tests': {'test': 'macOS'},
        'platforms': ['Linux'],
      });
      expect((await entry())['blocked'], hasLength(2));
      await app.db.customStatement(
        "DELETE FROM operations WHERE kind='constraints'",
      );
      final thread = {
        'id': 'long-thread-id',
        'order': sha,
        'task': 1,
        'head': doc['commit'],
        'required': true,
        'done': false,
      };
      await store('thread', 'a', thread);
      expect((await entry())['status'], 'stale');
      await store('thread', 'a', {...thread, 'done': true});
      await expectLater(decide(initial), throwsA(isA<Denied>()));
      await decide(await entry());
      expect(
        await app.db.rows(
          "SELECT * FROM operations WHERE kind='threadDecision'",
        ),
        hasLength(1),
      );
    },
  );

  Future<RowData> operation(
    String page, {
    String op = '',
    String ref = '',
    RowData fields = const {},
    RowData who = user,
    int cursor = 0,
  }) => app.operations
      .handle({
        'action': 'operations',
        'page': page,
        'project': key,
        'op': op,
        'ref': ref,
        'fields': fields,
        'cursor': cursor,
      }, () async => who)
      .then((result) {
        const manuals = {
          'p86': 'Permissions',
          'p88': 'Review',
          'p91': 'Disturbance',
          'p92': 'Disturbance',
          'machines': 'Testing machines',
          'pairing': 'Testing machines',
          'recovery': 'Restarting',
        };
        final cards = result['cards'] as List;
        if (manuals.containsKey(page)) {
          final manual = cards.removeLast();
          expect(manual['title'], 'Manual · ${manuals[page]}');
          expect(manual['url'], contains('docs/handbook.md#L'));
        } else if (page == 'queue') {
          expect(cards.first['lines'], contains('Manual · Blocked order'));
          expect(cards.first['url'], endsWith('#L17-L19'));
        }
        return result;
      });
  Future<RowData> job() async => jsonDecode(
    (await app.db.rows("SELECT body FROM operations WHERE kind='run'"))
        .single['body'],
  );
  Future<String> enqueue() async {
    await export();
    await decide(await entry());
    await decide(await entry(), evidence: 'Verified in fixture');
    final approved = await entry();
    final fields = {'approval': approved['token']};
    await operation('queue', op: 'enqueue', ref: '1', fields: fields);
    await operation('queue', op: 'enqueue', ref: '1', fields: fields);
    return (await job())['id'];
  }

  Future<void> budget(int seconds) async {
    await operation(
      'budgets',
      op: 'limit',
      fields: {
        'Currency': 'EUR',
        'Seconds': '$seconds',
        'Cent': '0',
        'Warning off %': '80',
      },
    );
  }

  test('local queue enforces approval, budget, single launch, timeline cursor and final settlement', () async {
    await expectLater(
      operation('queue', op: 'enqueue', ref: '1'),
      throwsA(isA<Denied>()),
    );
    final id = await enqueue();
    await budget(5);
    await operation('queue', op: 'start', ref: id);
    expect((await job())['state'], 'blocked');
    final cursor = (await operation('timeline'))['cursor'];
    await budget(50);
    await operation('queue', op: 'start', ref: id);
    await operation('queue', op: 'start', ref: id);
    for (var i = 0; i < 100; i++) {
      if ((await job())['state'] == 'passed') break;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    final result = await job();
    expect(result['state'], 'passed', reason: result.toString());
    expect(result['results'].keys, orderedEquals(gitChecks));
    final events = await operation('timeline', cursor: cursor);
    expect(events['cards'], hasLength(4));
    expect(
      (await operation('timeline', cursor: events['cursor']))['cards'],
      isEmpty,
    );
    expect(
      (await operation('budgets'))['cards'].last['lines'].join(' '),
      contains('Measured'),
    );
    expect(
      jsonDecode(
        (await app.db.rows("SELECT body FROM operations WHERE kind='usage'"))
            .single['body'],
      )['reserved'],
      false,
    );
  });

  test('real loopback pairing, reservation, budget change, clean clone and acknowledged results', () async {
    await app.access.bootstrap('writer', 'synthetic password only');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    io.serveRequests(server, app.handler(server.port));
    addTearDown(() => server.close(force: true));
    final info = await machineProfile(Directory.current, 1);
    final machines = await operation(
      'machines',
      op: 'add',
      fields: {'Name': 'Host', 'Skills JSON': jsonEncode(info)},
    );
    final node = machines['cards'][1]['lines'][0] as String;
    await expectLater(
      operation('pairing', who: reviewer),
      throwsA(isA<Denied>()),
    );
    final invitation = await operation('pairing', op: 'invite', ref: node);
    final code = invitation['cards'][0]['lines'][1];
    // An invalid capability set must leave the single-use invitation intact.
    await expectLater(
      nodeSend(server.port, {
        'op': 'accept',
        'code': code,
        'node': node,
        'project': key,
        'token': 'x' * 48,
        'capabilities': {...info, 'slots': 0},
      }),
      throwsFormatException,
    );
    Future<RowData> storedNode(String kind) async => jsonDecode(
      (await app.db.rows(
        'SELECT body FROM operations WHERE project=? AND kind=? AND id=?',
        [key, kind, node],
      )).single['body'],
    );
    expect((await storedNode('pair'))['state'], 'invited');
    final client = NodeClient(state, app.board.projects);
    final messages = <String>[];
    Future<void> run(String op, {String? id}) => client.run(
      [
        op,
        key,
        node,
        '${server.port}',
        '--load-percent',
        '20',
        if (op == 'pair') ...['--slots', '2'],
        if (id != null) ...['--run', id],
      ],
      prompt: (_) => code,
      show: messages.add,
    );
    await run('pair');
    expect((await storedNode('pair'))['state'], 'pending');
    expect((await storedNode('machine'))['slots'], 2);
    expect((await storedNode('machine'))['verified'], isFalse);
    await expectLater(run('pair'), throwsFormatException);
    await expectLater(run('heartbeat'), throwsFormatException);
    final mark = messages.first.split(' ').last;
    await expectLater(
      operation('pairing', op: 'confirm', ref: node, fields: {'mark': 'wrong'}),
      throwsA(isA<Denied>()),
    );
    await operation(
      'pairing',
      op: 'confirm',
      ref: node,
      fields: {'mark': mark},
    );
    await run('heartbeat');
    await operation('machines', op: 'verify', ref: node);
    final id = await enqueue();
    final view = await operation(
      'scheduling',
      op: 'target',
      ref: id,
      fields: {'System': info['os'], 'Architecture': info['arch']},
    );
    final offer = view['cards'].last;
    expect(offer['actions'], isNotEmpty, reason: offer.toString());
    await operation(
      'scheduling',
      op: 'offer',
      ref: id,
      fields: offer['actions'].single['fixed'],
    );
    await run('claim', id: id);
    expect((await job())['state'], 'leased');
    await expectLater(run('claim', id: id), throwsFormatException);
    File('${state.path}/projects.json')
        .writeAsStringSync(jsonEncode({key: checkout.path}));
    File('${checkout.path}/untracked')
        .writeAsStringSync('local changes stay here');
    await budget(1);
    await expectLater(run('run', id: id), throwsFormatException);
    expect((await job())['state'], 'leased');
    await budget(100);
    await run('run', id: id);
    expect((await job())['state'], 'passed');
    expect((await job())['clean'], isTrue);
    expect(
      File('${checkout.path}/untracked').readAsStringSync(),
      'local changes stay here',
    );
    expect(
      (await operation('isolated_check'))['cards'].single['lines'],
      contains('Adjusted'),
    );
    await run('upload', id: id);
    expect(
      await app.db.rows("SELECT * FROM operations WHERE kind='receipt'"),
      hasLength(1),
    );
    expect(jsonEncode(messages), isNot(contains(code)));
    await operation('pairing', op: 'revoke', ref: node);
    await expectLater(run('heartbeat'), throwsFormatException);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'durable outbox deduplicates acknowledged events and retries lost replies',
    () async {
      final path = File('${state.path}/outbox.sqlite3');
      final out = NodeOutbox(path);
      const event = {'op': 'stopped', 'reason': 'checked'};
      out
        ..add(event)
        ..add(event);
      final received = <String>[];
      var calls = 0;
      Future<RowData> send(RowData message) async {
        if (message['op'] == 'sync')
          return {'received': received, 'cancel': false};
        calls++;
        received.add(message['event']);
        throw const SocketException('response lost');
      }

      await expectLater(out.flush(send), throwsA(isA<SocketException>()));
      expect(await NodeOutbox(path).flush(send), isFalse);
      received.clear();
      await out.flush(send);
      expect(calls, 1);
    },
  );
  test('unused reservations expire while started jobs require manual reconciliation', () async {
    final id = await enqueue();
    final pending = await job();
    final node = 'a' * 32;
    await store('machine', node, {'id': node, 'slots': 1, 'free': 0});
    await store('usage', id, {
      'reserved': true,
      'currency': 'EUR',
      'cents': 0,
      'seconds': 15,
    });
    final reservation = {
      ...pending,
      'state': 'leased',
      'node': node,
      'offer': node,
      'lease': 'opaque',
      'until': 1,
    };
    await store('run', id, reservation);
    await operation('queue');
    final released = await job();
    expect(released['state'], 'waiting');
    expect(released.containsKey('lease'), isFalse);
    expect(
      await app.db.rows("SELECT * FROM operations WHERE kind='usage'"),
      isEmpty,
    );
    await store('run', id, {
      ...reservation,
      'state': 'remote',
      'started': pending['created'],
    });
    await operation('recovery');
    expect((await job())['state'], 'interrupted');
    await expectLater(
      operation(
        'queue',
        op: 'close',
        ref: id,
        fields: {'Reason': 'cannot auto-close'},
      ),
      throwsA(isA<Denied>()),
    );
    await store('run', id, {
      ...await job(),
      'late': {'stop': 'confirmed stop'},
    });
    await expectLater(
      operation(
        'recovery',
        op: 'end',
        ref: id,
        fields: {'Reason': 'checked', 'binding': 'stale'},
      ),
      throwsA(isA<Denied>()),
    );
    final recovery = await operation('recovery');
    final fixed = recovery['cards'].single['actions'].first['fixed'] as RowData;
    await operation(
      'recovery',
      op: 'end',
      ref: id,
      fields: {'Reason': 'checked', ...fixed},
    );
    expect((await job())['state'], 'cancelled');
  });
  test('changed approval at the same checkout blocks a queued job', () async {
    final id = await enqueue();
    await app.db.customStatement(
      "DELETE FROM order_decisions WHERE stage='review'",
    );
    await operation('queue', op: 'start', ref: id);
    expect((await job())['state'], 'blocked');
    expect((await job())['results'], isEmpty);
  });
  test(
    'retry binds profile, prefix, approval and budget, exports reproduction',
    () async {
      final id = await enqueue();
      final failed = await job();
      final profile = await captureEnvironment(checkout);
      failed.addAll({
        'profile': profile,
        'state': 'failed',
        'results': {
          'commit': {'ok': true, 'end': 10},
          'tree': {'ok': false, 'end': 14},
          'whitespace': {'ok': true, 'end': 18},
        },
      });
      await app.db.customStatement(
        "UPDATE operations SET body=? WHERE kind='run'",
        [jsonEncode(failed)],
      );
      final report = (await operation('reproduction'))['cards'].single;
      final data = jsonDecode(report['export']);
      final result = await reproduce(data, checkout, step: 'tree');
      expect(result['state'], 'passed');
      final response = await operation(
        'reproduction',
        op: 'compare',
        ref: data['checksum'],
        fields: {'Result JSON': jsonEncode(result)},
      );
      expect(
        response['cards'].single['lines'],
        contains('Profile is the same'),
      );
      await expectLater(
        operation(
          'reproduction',
          op: 'compare',
          ref: data['checksum'],
          fields: {
            'Result JSON': jsonEncode({...result, 'origin': 'other'}),
          },
        ),
        throwsA(isA<Denied>()),
      );
      Future<RowData> preview() async => (await operation(
        'retry_plan',
        op: 'preview',
        ref: id,
      ))['cards'].single;
      final first = await preview();
      expect(first['lines'], contains('Reusable · commit'));
      expect(first['lines'], contains('Requirements · tree, whitespace'));
      Future<RowData> confirm(RowData card) => operation(
        'retry_plan',
        op: 'confirm',
        ref: id,
        fields: card['actions'].single['fixed'],
      );
      await budget(9);
      await expectLater(confirm(first), throwsA(isA<Denied>()));
      await budget(50);
      await expectLater(confirm(first), throwsA(isA<Denied>()));
      final next = await preview();
      File('${checkout.path}/pubspec.lock').writeAsStringSync('changed');
      await expectLater(confirm(next), throwsA(isA<Denied>()));
      final diff = await operation(
        'environment_diff',
        op: 'compare',
        fields: {'Profile A': id, 'Profile B': 'Current'},
      );
      expect(
        diff['cards'][1]['lines'].join(' '),
        contains('locks.pubspec.lock'),
      );
      final changed = await preview();
      expect(changed['lines'], contains('Reusable · None'));
      await confirm(changed);
      await confirm(changed);
      final rows = await app.db.rows(
        "SELECT body FROM operations WHERE kind='run' AND id!=?",
        [id],
      );
      final child = jsonDecode(rows.single['body']);
      expect(child['checks'], gitChecks);
      expect(child['parent'], id);
      File('${checkout.path}/pubspec.lock').writeAsStringSync('changed again');
      await operation('queue', op: 'start', ref: child['id']);
      final blocked = await app.db.rows(
        "SELECT body FROM operations WHERE kind='run' AND id!=?",
        [id],
      );
      expect(
        jsonDecode(blocked.single['body'])['reason'],
        'Test environment modified.',
      );
    },
    timeout: Timeout(Duration(minutes: 2)),
  );

  test(
    'stable decision requires scoped real current checks and a current binding',
    () async {
      await expectLater(
        operation('stable_gate', who: reviewer),
        throwsA(isA<Denied>()),
      );
      final cards = (await operation('stable_gate'))['cards'];
      expect(cards, hasLength(10));
      Future<RowData> approve(RowData card) => operation(
        'stable_gate',
        op: 'decide',
        ref: card['actions'].last['ref'],
        fields: {'Decision': 'Approve', 'Reason': 'Reviewed'},
      );
      await expectLater(approve(cards.first), throwsA(isA<Denied>()));
      Future<RowData> record(String mode) => operation(
        'stable_gate',
        op: 'import',
        fields: {
          'Evidence of JSON': jsonEncode({
            'commit': stableCandidate,
            'checks': {
              for (final row in cards.skip(1))
                row['title']: {
                  'mode': mode,
                  'commit': stableCandidate,
                  'status': 'passed',
                  'at': app.access.now(),
                  'reference': 'Example',
                },
            },
          }),
        },
      );
      final sim = (await record('simulated'))['cards'].first;
      await expectLater(approve(sim), throwsA(isA<Denied>()));
      final current = (await record('real'))['cards'].first;
      await expectLater(approve(sim), throwsA(isA<Denied>()));
      final approval = await approve(current);
      expect(
        jsonDecode(approval['cards'].first['export'])['decision']['actor'],
        user['name'],
      );
    },
  );
  test('stability imports are atomic, previews are bound and PR comparisons expire', () async {
    final head = await app.checkoutHead(key);
    expect(head, isNotNull);
    RowData sample(String run, String result) => {
      'commit': head,
      'platform': 'Linux',
      'sdk': 'Flutter 3',
      'test': 'Widget',
      'run': run,
      'result': result,
    };
    Future<RowData> importRows(List<RowData> rows) => operation(
      'stability',
      op: 'import',
      fields: {'Test series JSON': jsonEncode(rows)},
    );
    final first = await importRows([
      sample('one', 'failed'),
      sample('two', 'passed'),
      sample('three', 'incomplete'),
    ]);
    final row = first['cards'].last;
    expect(row['title'], 'Potentially unstable · Widget');
    expect(row['lines'], contains('1 Error in 2 Runs'));
    final token = row['actions'].single['ref'];
    Future<RowData> preview() async => (await operation(
      'stability',
      op: 'preview',
      ref: token,
    ))['cards'].last['actions'].single['fixed'];
    final fields = await preview();
    await expectLater(
      importRows([sample('four', 'failed'), sample('one', 'passed')]),
      throwsA(isA<Denied>()),
    );
    expect(await preview(), fields);
    await importRows([sample('four', 'failed')]);
    await expectLater(
      operation('stability', op: 'create', ref: token, fields: fields),
      throwsA(isA<Denied>()),
    );
    final current = await preview();
    for (var i = 0; i < 2; i++) {
      final created = await operation(
        'stability',
        op: 'create',
        ref: token,
        fields: current,
      );
      expect(created['cards'].last['lines'], contains('Linked task #2'));
    }
    expect(await app.db.rows('SELECT id FROM tasks'), hasLength(2));
    await expectLater(
      operation(
        'stability',
        op: 'preview',
        ref: token,
        who: {...reviewer, 'role': 'viewer'},
      ),
      throwsA(isA<Denied>()),
    );
    final base = {
      'commit': 'a' * 40,
      'environment': 'local',
      'coverage': 70,
      'run': 'first',
      'findings': ['old', 'kept'],
    };
    final report = await operation(
      'pr_quality',
      op: 'compare',
      fields: {
        'Measurements JSON': jsonEncode({
          'number': 17,
          'base': base,
          'head': {
            ...base,
            'commit': head,
            'coverage': 71,
            'findings': ['new', 'new', 'kept'],
            'run': 'second',
          },
        }),
      },
    );
    expect(
      report['cards'].last['lines'],
      containsAll([
        'New · new',
        'Fixed · old',
        'Unchanged · kept',
        'Unstable · Widget',
        'Coverage · +1.00 percentage points',
      ]),
    );
    await commit();
    expect(
      (await operation('pr_quality'))['cards'].last['lines'],
      contains('Open · Head changed or unknown'),
    );
  });
  test('analysis panels pin the Git tree, use scoped records and check sealed orders', () async {
    File('${checkout.path}/pubspec.yaml').writeAsStringSync(
      'name: testfixture\nflutter:\n  assets:\n    - icon.png\n',
    );
    await git(['add', 'pubspec.yaml']);
    await commit();
    final head = await app.checkoutHead(key);
    File('${checkout.path}/pubspec.yaml').writeAsStringSync('name: other\n');
    File('${checkout.path}/icon.png').writeAsStringSync('local');
    await enqueue();
    await app.db.customStatement(
      "INSERT INTO operations VALUES('foreign','test','private','{}')",
    );
    final viewer = {...reviewer, 'role': 'viewer'};
    for (var i = 0; i < 10; i++) {
      final page = await operation('reports$i', who: viewer);
      final cards = page['cards'] as List;
      expect(cards, hasLength(10), reason: 'reports$i');
      for (final (j, card) in cards.indexed) {
        expect(card['actions'], isEmpty);
        expect(card['export'], isA<String>(), reason: card.toString());
        final output = jsonDecode(card['export']);
        final phase = 101 + i * 10 + j;
        expect(output['schema'], 'factory.analysis.v1');
        expect(output['phase'], phase);
        expect(output['project'], key);
        expect(output['head'], [7, 8].contains(i) ? head : null);
        if (phase == 131) expect(output['emptySources'], contains('tests'));
        if (phase == 171) expect(output['items'], ['icon.png']);
        if (phase == 191 || phase == 192 || phase == 193)
          expect(output['items'], isEmpty);
        if (phase == 200) expect(output['items'].single['missing'], isEmpty);
      }
    }
    await expectLater(
      operation('reports7', op: 'enqueue'),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      operation('reports9', who: {...viewer, 'projects': []}),
      throwsA(isA<Denied>()),
    );
  });
  test(
    'analysis rejects absent manifests, Git links and changed origin',
    () async {
      Future<void> blocked(int i) async {
        final cards = (await operation('reports$i'))['cards'];
        expect(cards.single['title'], 'Test bench open');
        expect(cards.single.containsKey('export'), isFalse);
      }

      await blocked(7);
      File('${checkout.path}/private').writeAsStringSync('name: private');
      await git(['add', 'private']);
      final blob = await Process.run('git', [
        '-C',
        checkout.path,
        'rev-parse',
        ':private',
      ]);
      await git([
        'update-index',
        '--add',
        '--cacheinfo',
        '120000,${blob.stdout.toString().trim()},pubspec.yaml',
      ]);
      await commit();
      await blocked(7);
      final links = (await operation('reports8'))['cards'][7];
      expect(jsonDecode(links['export'])['items'], ['pubspec.yaml']);
      await git([
        'remote',
        'set-url',
        'origin',
        'https://github.com/sample_apps/other.git',
      ]);
      await blocked(8);
    },
  );
  test('invalid priority disables only the affected report export', () async {
    await app.db.customStatement(
      "UPDATE tasks SET details=json_set(details, '\$.priority', 'bad') WHERE id=1",
    );
    final cards = (await operation('reports0'))['cards'] as List;
    expect(cards, hasLength(10));
    expect(cards.first, isNot(contains('export')));
    expect(cards.first['lines'], [
      'Measurement incomplete · Check input data.',
    ]);
    expect(jsonDecode(cards[2]['export'])['items'], [
      [1],
    ]);
    // The reference ranks every record before filtering closed tasks.
    await app.db.customStatement("UPDATE tasks SET state='done' WHERE id=1");
    expect(
      (await operation('reports0'))['cards'].first,
      isNot(contains('export')),
    );
  });
  test('completed tasks mean no findings despite a populated source', () async {
    await app.db.customStatement("UPDATE tasks SET state='done' WHERE id=1");
    final first = (await operation('reports0'))['cards'].first;
    final output = jsonDecode(first['export']);
    expect(output['items'], isEmpty);
    expect(output['emptySources'], isEmpty);
    expect(output['status'], 'No findings');
  });
  test(
    'analysis only truncates preview lines, preserving complete exports',
    () async {
      for (int i = 1; i <= 64; i++) {
        await app.db.write(
          () => app.board.change({'project': key, 'title': 'Entry $i'}, user),
        );
      }
      final first = (await operation('reports0'))['cards'].first;
      expect(first['lines'], hasLength(43));
      expect(jsonDecode(first['export'])['items'], hasLength(65));
    },
  );
  Future<RowData> perform(
    String page,
    RowData action, {
    RowData values = const {},
    RowData who = user,
  }) => operation(
    page,
    who: who,
    ref: action['ref'],
    op: action['op'],
    fields: {...action['fixed'], ...values},
  );
  Future<RowData> sourcePreview(
    String order, {
    String path = 'README.md',
    int start = 1,
    int end = 1,
  }) async {
    final result = await operation(
      'p71',
      op: 'preview',
      ref: order,
      fields: {
        'Sources JSON': jsonEncode([
          {'path': path, 'start': start, 'end': end},
        ]),
      },
    );
    return result['cards'].first;
  }

  Future<String> createSources() async {
    app.shared.add(key);
    File('${checkout.path}/README.md')
        .writeAsStringSync('Héllo!\ntwo\nthree\n');
    await git(['add', 'README.md']);
    await commit();
    return (await export())['sha256'];
  }

  test(
    'worker sources enforce opt-in, project paths, pins and preview bindings',
    () async {
      final order = await createSources();
      app.shared.remove(key);
      await expectLater(sourcePreview(order), throwsA(isA<Denied>()));
      app.shared.add(key);
      for (final path in [
        '../README.md',
        'docs/../README.md',
        'docs/test.dart',
        '.env',
      ]) {
        await expectLater(
          sourcePreview(order, path: path),
          throwsA(isA<Denied>()),
        );
      }
      await expectLater(sourcePreview(order, end: 81), throwsA(isA<Denied>()));
      final preview = await sourcePreview(order);
      expect(preview['lines'].single, contains('Héllo!'));
      final bind = preview['actions'].single;
      await expectLater(
        perform('p71', bind, values: {'preview': 'old'}),
        throwsA(isA<Denied>()),
      );
      await expectLater(
        perform('p71', bind, who: {...reviewer, 'role': 'viewer'}),
        throwsA(isA<Denied>()),
      );
      final result = await perform('p71', bind);
      final data = jsonDecode(result['cards'].last['export']);
      expect(data['sources'].single['size'], 7);
      expect(await verifySourceFile(root, checkout, data), isTrue);
      data['sources'].single['size'] = 8;
      expect(await verifySourceFile(root, checkout, data), isFalse);
      final action = (await operation('p72'))['cards'].first['actions'].single;
      final role = action['fields']['Role'].first;
      final context = await perform(
        'p72',
        action,
        values: {
          'Role': role,
          'Rules JSON': '{"required":["README.md"],"types":["md"],"limit":6}',
        },
      );
      expect(jsonDecode(context['cards'].last['export'])['blocked'], [
        'README.md',
      ]);
      await commit();
      expect((await operation('p71'))['cards'].last['lines'].first, 'Stale');
      expect((await operation('p72'))['cards'], isEmpty);
      await expectLater(perform('p71', bind), throwsA(isA<Denied>()));
      app.shared.remove(key);
      expect(jsonEncode(await operation('p71')), isNot(contains('README.md')));
    },
  );
  test('worker context deduplicates ranges, prioritizes required paths and reports missing types', () {
    final x = {'path': 'a.md', 'size': 5, 'start': 1, 'end': 2},
        y = {...x, 'path': 'z.txt'};
    const policy = {
      'required': ['z.txt'],
      'types': ['txt', 'md'],
      'limit': 5,
    };
    expect(
      selectWorkerContext([x, y, x], policy),
      selectWorkerContext([y, x], policy),
    );
    expect(
      selectWorkerContext(
        [x, y],
        {
          ...policy,
          'required': ['a.md', 'z.txt', 'b'],
          'types': ['md'],
          'limit': 4,
        },
      )['blocked'],
      ['a.md', 'b', 'z.txt'],
    );
    expect(
      () => selectWorkerContext([x, y], {...policy, 'limit': 65537}),
      throwsA(isA<Denied>()),
    );
  });
  test(
    'worker obligations, independent transfers, replay and source invalidation',
    () async {
      final order = await createSources();
      expect(
        (await operation('p74'))['cards'].single['title'],
        contains('blocked'),
      );
      await perform('p71', (await sourcePreview(order))['actions'].single);
      final checked = await operation(
        'p73',
        op: 'check',
        ref: order,
        fields: {
          'Specifications JSON': '{"include":["a"],"exclude":["a"],"platforms":[],"tests":{"test":"linux"}}',
        },
      );
      final questions = (checked['cards'] as List).skip(1);
      expect(questions, hasLength(2));
      expect((await entry())['blocked'], hasLength(2));
      for (final q in questions) {
        await perform(
          'p73',
          q['actions'].single,
          values: {'Status': 'Resolved', 'Answer': 'Checked'},
        );
      }
      expect((await entry())['blocked'], isEmpty);
      Future<RowData> next() async =>
          (await operation('p74', who: reviewer))['cards'].single;
      final first = (await next())['actions'].single;
      Future<RowData> submit(
        RowData action,
        RowData actor, [
        String result = 'Accept',
      ]) => perform(
        'p74',
        action,
        who: actor,
        values: {'Decision': result, 'Reason': 'ok', 'Evidence': 'test'},
      );
      await expectLater(submit(first, user), throwsA(isA<Denied>()));
      await submit(first, reviewer);
      await expectLater(submit(first, reviewer), throwsA(isA<Denied>()));
      final second = (await next())['actions'].single;
      await expectLater(submit(second, reviewer), throwsA(isA<Denied>()));
      final third = {...reviewer, 'name': 'qa'};
      await submit(second, third, 'Return');
      for (final who in [reviewer, third, reviewer, third]) {
        await submit((await next())['actions'].single, who);
      }
      final result = await next();
      expect(result['actions'], isEmpty);
      final data = jsonDecode(result['export']);
      expect(validateHandoff(data), 4);
      data['events'].last['commit'] = 'old';
      expect(() => validateHandoff(data), throwsA(isA<Denied>()));
      await perform(
        'p71',
        (await sourcePreview(order, start: 2, end: 2))['actions'].single,
      );
      expect((await entry())['blocked'], hasLength(2));
      expect((await next())['title'], contains('blocked'));
    },
  );
  test('worker routing detects lost review and requires a fresh administrator decision', () async {
    final base = jsonDecode((await operation('p75'))['cards'].first['export']);
    expect(routingDiff(base, base), isEmpty);
    base['Dart']['roles'] = ['qa'];
    base['Dart']['checks'] = ['tests'];
    final result = await operation(
      'p75',
      op: 'compare',
      fields: {'Rules JSON': jsonEncode(base)},
    );
    final changes = jsonDecode(result['cards'].last['export']);
    expect(changes, hasLength(2));
    expect(changes.first['lostReview'], isTrue);
    final action = result['cards'].last['actions'].single;
    Future<RowData> accept(RowData who) =>
        perform('p75', action, who: who, values: {'Reason': 'Reviewed'});
    await expectLater(accept(reviewer), throwsA(isA<Denied>()));
    await accept(user);
    await expectLater(accept(user), throwsA(isA<Denied>()));
    expect(jsonDecode((await operation('p75'))['cards'].first['export']), base);
    expect(
      await app.db.rows(
        "SELECT id FROM operations WHERE kind='routingHistory'",
      ),
      hasLength(1),
    );
  });
  final second = {...reviewer, 'name': 'backup'};
  Future<void> members() async {
    for (final who in [user, reviewer, second]) {
      await app.db.customStatement(
        "INSERT INTO accounts VALUES(?,?,?,?,1,X'00',X'00')",
        [who['name'], who['name'], who['role'], jsonEncode(who['projects'])],
      );
    }
  }

  test(
    'review routing uses longest match, delegation expiry and operator status',
    () {
      const users = {'a': 'operator', 'b': 'admin', 'c': 'viewer'};
      const row = {'area': 'ui/', 'owner': 'a', 'backup': 'b', 'until': 100};
      expect(assignedOwner(row, users, 50), 'b');
      expect(assignedOwner(row, users, 100), 'a');
      expect(assignedOwner(row, {'b': 'admin'}, 50), isNull);
      expect(reviewCandidates(['ui/a'], [row], users, 'a', {}, 101), isEmpty);
      expect(reviewCandidates(['ui/a'], [row], users, 'a', {}, 10), ['b']);
      expect(
        reviewCandidates(['ui/a', 'other'], [row], users, 'z', {}, 101),
        isEmpty,
      );
      expect(
        reviewCandidates(
          ['ui/x/a'],
          [
            row,
            {...row, 'area': 'ui/x/', 'owner': 'c'},
          ],
          users,
          'z',
          {},
          101,
        ),
        isEmpty,
      );
      expect(
        reviewCandidates(
          ['ui/x/a', 'ui/b'],
          [
            row,
            {...row, 'area': 'ui/x/', 'owner': 'b'},
          ],
          users,
          'z',
          {'a': 2},
          101,
        ),
        ['b', 'a'],
      );
    },
  );
  Future<Future<RowData> Function(String, RowData, {int status})>
  session() async {
    final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => listener.close(force: true));
    io.serveRequests(listener, app.handler(listener.port));
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    addTearDown(() => client.close(force: true));
    String? cookie, sid;
    Future<RowData> post(String path, RowData value, {int status = 200}) async {
      final uri = Uri.http('127.0.0.1:${listener.port}', '/api/$path');
      final req = await client.postUrl(uri);
      req.followRedirects = false;
      req.headers.set('Origin', uri.origin);
      req.headers.contentType = ContentType.json;
      if (cookie != null) {
        req.headers.set('Cookie', cookie!);
        req.headers.set('X-Factory-Session', sid!);
      }
      final bytes = utf8.encode(jsonEncode(value));
      req.contentLength = bytes.length;
      req.add(bytes);
      final result = await req.close();
      expect(result.statusCode, status);
      final body =
          jsonDecode(await result.transform(utf8.decoder).join()) as RowData;
      if (path == 'login' && status == 200) {
        cookie = result.headers.value('Set-Cookie')!.split(';').first;
        sid = body['sid'].toString();
      }
      return body;
    }

    return post;
  }

  test(
    'personal inbox follows the current session, order and project grant',
    () async {
      const password = 'inbox synthetic passphrase';
      await app.access.bootstrap('writer', password);
      final post = await session();
      Future<RowData> inbox({
        String op = '',
        String ref = '',
        int status = 200,
      }) => post('overview', {
        'action': 'operations',
        'project': key,
        'page': 'p90',
        'op': op,
        'ref': ref,
      }, status: status);
      Future<void> switchUser(String name) async {
        await post('account', {'action': 'logout'});
        await post('login', {'name': name, 'password': password});
      }

      Future<void> assign(RowData doc) async {
        final id = doc['sha256'];
        final row = {
          'ref': id,
          'people': ['writer', 'other', 'other'],
          'due': app.access.now() + 3600,
        };
        // Retry an identical delivery. It must not duplicate the notification.
        await store('assignment', id, row);
        await store('assignment', id, row);
      }

      await post('login', {'name': 'writer', 'password': password});
      await post('account', {
        'action': 'create',
        'name': 'other',
        'password': password,
        'enabled': true,
        'role': 'operator',
        'projects': [key],
      });
      await assign(await export());
      final first = (await inbox())['cards'];
      expect(first.first['title'], '1 unread · 1 Processes');
      final ref = first.last['actions'].singleWhere(
        (a) => a['op'] == 'done',
      )['ref'];
      expect(
        (await inbox(op: 'done', ref: ref))['cards'].first['title'],
        '0 unread · 1 Processes',
      );
      await switchUser('other');
      expect((await inbox())['cards'].first['title'], '1 unread · 1 Processes');
      await inbox(op: 'done', ref: ref, status: 400);
      await switchUser('writer');
      expect((await inbox())['cards'].first['title'], '0 unread · 1 Processes');
      await assign(
        await export(values: {...fields, 'tests': 'Additional case'}),
      );
      expect((await inbox())['cards'].first['title'], '1 unread · 1 Processes');
      await switchUser('other');
      final allowed = jsonEncode(await inbox());
      expect(allowed, contains('Review assignment'));
      expect(allowed, contains('github.com'));
      // Keep this session alive to prove that permissions are read on every request.
      await app.db.customStatement(
        "UPDATE accounts SET projects='[]' WHERE name='other'",
      );
      final denied = jsonEncode(await inbox(status: 403));
      expect(denied, isNot(contains('Review assignment')));
      expect(denied, isNot(contains('github.com')));
    },
  );

  test('review assignments recheck enabled members and scope inbox state by account', () async {
    await members();
    final order = await export();
    final fields = {
      'Area': 'lib/',
      'Account': 'other',
      'Delegate': 'backup',
      'Workflow': '${app.access.now() + 300}',
    };
    await expectLater(
      operation('p86', op: 'set', who: reviewer, fields: fields),
      throwsA(isA<Denied>()),
    );
    await operation('p86', op: 'set', fields: fields);
    expect((await operation('p86'))['cards'].last['lines'].first, 'backup');
    final paths = await operation(
      'p87',
      op: 'paths',
      ref: order['sha256'],
      fields: {'Paths JSON': '["lib/file.dart"]'},
    );
    final assign = paths['cards'].single['actions'].last;
    expect(assign['op'], 'assign');
    await perform('p87', assign);
    final inbox = await operation('p90', who: second);
    expect(inbox['cards'].first['title'], '1 unread · 1 Processes');
    final defer = inbox['cards'].last['actions'][1];
    await expectLater(
      perform('p90', defer, who: reviewer),
      throwsA(isA<Denied>()),
    );
    expect(
      (await perform('p90', defer, who: second))['cards'].last['lines'][1],
      'defer',
    );
    await store('inbox', defer['ref'], {
      'state': 'defer',
      'until': app.access.now() - 1,
    });
    expect(
      (await operation('p90', who: second))['cards'].last['lines'][1],
      'open',
    );
    await app.db.customStatement(
      "UPDATE accounts SET enabled=0 WHERE name='backup'",
    );
    expect(
      (await operation('p86'))['cards'].last['lines'].first,
      contains('unclear'),
    );
    expect((await operation('p87'))['cards'].single['actions'], hasLength(1));
    expect(
      await app.db.rows(
        "SELECT id FROM audit WHERE action='ownership.changed'",
      ),
      hasLength(2),
    );
  });
  test('review anchor blocks approval, rejects stale tokens and keeps decision evidence', () async {
    File('${checkout.path}/README.md').writeAsStringSync('one\ntwo\nthree');
    await git(['add', 'README.md']);
    await commit();
    final doc = await export();
    final fields = {
      'Order': '1',
      'Baseline': doc['commit'],
      'Path': 'README.md',
      'Page': 'head',
      'From': '1',
      'Until': '2',
      'Type': 'Required',
      'Text': 'review',
    };
    await expectLater(
      operation('p88', op: 'new', fields: {...fields, 'Path': '../README.md'}),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      operation('p88', op: 'new', fields: {...fields, 'Until': '81'}),
      throwsA(isA<Denied>()),
    );
    final opened = await operation(
      'p88',
      op: 'new',
      fields: fields,
      who: reviewer,
    );
    final action = opened['cards'].last['actions'].single;
    expect((await entry())['blocked'].single, contains('Obligatory results'));
    Future<RowData> reply(RowData button, String choice) => perform(
      'p88',
      button,
      who: reviewer,
      values: {'Action': choice, 'Text': 'checked'},
    );
    final closed = await reply(action, 'Resolve');
    expect((await entry())['blocked'], isEmpty);
    await expectLater(reply(action, 'Reopen'), throwsA(isA<Denied>()));
    final reopened = await reply(
      closed['cards'].last['actions'].single,
      'Reopen',
    );
    expect((await entry())['blocked'], isNotEmpty);
    await reply(reopened['cards'].last['actions'].single, 'Resolve');
    await decide(await entry());
    final snapshot = (await operation('p88'))['cards'];
    expect(snapshot[1]['title'], 'Decision · spec');
    expect(snapshot[1]['lines'], contains(action['ref']));
    await commit();
    expect((await operation('p88'))['cards'].last['lines'].first, 'Stale');
    await expectLater(
      reply(snapshot.last['actions'].single, 'Reopen'),
      throwsA(isA<Denied>()),
    );
  });
  test('review exceptions cannot waive integrity, rights or hardware and require independent active access', () async {
    await members();
    final doc = await export();
    final until = app.access.now() + 3600;
    Future<RowData> requestRule(String rule) => operation(
      'p89',
      op: 'request',
      who: reviewer,
      ref: doc['sha256'],
      fields: {'Rule': rule, 'Reason': 'Known issue', 'Until': '$until'},
    );
    for (final rule in ['Hardware', 'Integrity', 'Rights']) {
      await expectLater(requestRule(rule), throwsA(isA<Denied>()));
    }
    await requestRule('Documentation');
    final action = (await operation(
      'p89',
      who: second,
    ))['cards'].last['actions'].single;
    await expectLater(perform('p89', action), throwsA(isA<Denied>()));
    await expectLater(
      perform('p89', action, who: reviewer),
      throwsA(isA<Denied>()),
    );
    final approved = (await perform('p89', action, who: second))['cards'].last;
    expect(approved['lines'], contains('Effective'));
    final waiver = jsonDecode(approved['export']) as RowData;
    expect(waiverExpiry(waiver, until), 'Expired');
    expect(
      validWaiver(waiver, doc['sha256'], {
        'other': 'operator',
        'backup': 'operator',
      }, until),
      isFalse,
    );
    expect(
      (await operation('p90', who: reviewer))['cards'].last['lines'].first,
      contains('Derogation'),
    );
    await app.db.customStatement(
      "UPDATE accounts SET role='viewer' WHERE name='backup'",
    );
    expect(
      (await operation('p89'))['cards'].last['lines'],
      contains('Open or expired'),
    );
    expect((await operation('p90', who: reviewer))['cards'], hasLength(1));
  });
  test('availability excludes maintenance days, unknown minutes and non-overlapping runs', () async {
    const days = ['2026-01-01', '2026-01-02', '2026-01-03'];
    final result = serviceObjective(
      days,
      {
        '2026-01-01': [99, 100],
      },
      99,
      10,
      ['2026-01-02'],
    );
    expect(result['remaining'], 0);
    expect(result['unknown'], 2780);
    expect(serviceObjective(days, {}, 99, 10, [])['availability'], isNull);
    expect(
      () => serviceObjective(
        days,
        {
          '2026-01-01': [2, 1],
        },
        99,
        1,
        [],
      ),
      throwsA(isA<Denied>()),
    );
    expect(
      overlappingRuns(
        'api',
        ['1970-01-01', '1970-01-02'],
        ['1970-01-02'],
        [
          {'component': 'api', 'start': 100, 'end': 200},
          {'component': 'api', 'start': 86500},
        ],
        [
          {'id': 'a', 'started': 50, 'ended': 101},
          {'id': 'b', 'started': 200},
          {'id': 'c', 'started': 86499},
        ],
        87000,
      ),
      ['a'],
    );
    app.startSampling(0);
    final access = (await operation('p91', who: reviewer))['cards'];
    expect(access.single['title'], contains('Administrator required'));
    final set = ((await operation('p91'))['cards']).first['actions'].single;
    await expectLater(
      perform(
        'p91',
        set,
        values: {
          'Service': 'api',
          'Enter JSON': '{"days":3,"minimum":1,"target":99.5,"maintenance":["2026-02-29"]}',
        },
      ),
      throwsA(isA<Denied>()),
    );
    final report = await perform(
      'p91',
      set,
      values: {'Service': 'api', 'Enter JSON': set['fields']['Enter JSON']},
    );
    expect(
      jsonDecode(report['cards'].last['export'])['result']['trend'],
      hasLength(7),
    );
    expect(report['cards'].last['lines'], contains('Too few measurements'));
    final status = await serviceStatus(app, 0);
    expect(decodePublicStatus(jsonEncode(status)), status);
    expect(status['components']['board'], true);
    expect(status['components']['flutter'], isA<bool>());
    expect(status['history']['api'].values.single, [1, 1]);
  });
  test('incident privacy keeps the last explicit publication through private updates and resolution', () async {
    await members();
    final opened = (await operation(
      'p92',
      op: 'new',
      fields: {
        'Account': 'writer',
        'Severity': 'high',
        'Component': 'api,board',
      },
    ))['cards'].last;
    Future<dynamic> change(dynamic card, String stage, String text) async =>
        (await perform(
          'p92',
          card['actions'].first,
          values: {
            'Revision': stage,
            'Internal': 'internal-$text',
            'Draft': text,
          },
        ))['cards'].last;
    final draft = await change(opened, 'Cause recognised', 'Monitoring');
    Future<List> public() async {
      final response = await serviceStatus(app, 0);
      return decodePublicStatus(jsonEncode(response))['bulletins'];
    }

    expect(await public(), isEmpty);
    final published = (await perform(
      'p92',
      draft['actions'].last,
      values: {'Confirmation': 'PUBLICATIONS'},
    ))['cards'].last;
    final saved = await public();
    expect(
      saved.map((row) => row['component']),
      unorderedEquals(['api', 'board']),
    );
    for (final row in saved) {
      expect(
        row.keys,
        unorderedEquals(['component', 'published', 'at', 'stage', 'severity']),
      );
      expect(row['published'], 'Monitoring');
      expect(row['stage'], 'Cause recognised');
    }
    final observed = await change(published, 'Observation', 'New draft');
    expect(await public(), saved);
    await change(observed, 'Fixed', 'Resolution');
    expect(await public(), saved);
    expect(jsonEncode(saved), isNot(contains('internal-')));
    expect(jsonEncode(saved), isNot(contains('writer')));
    expect(
      await app.db.rows("SELECT id FROM tasks WHERE title LIKE 'Follow-up%'"),
      hasLength(1),
    );
  });

  test('incident transitions, merge, explicit publication and follow-up exclude private notes', () async {
    await members();
    Future<List> open(String component) async => (await operation(
      'p92',
      op: 'new',
      fields: {'Account': 'writer', 'Severity': 'hoch', 'Component': component},
    ))['cards'];
    expect(incidentComponents('api, board,api'), ['api', 'board']);
    expect(() => incidentComponents('api,privileged'), throwsA(isA<Denied>()));
    final first = (await open('board'))[1];
    final second = (await open('api,board'))[1];
    final merge = second['actions'].last;
    final combined = (await perform(
      'p92',
      merge,
      values: {'Incident': first['lines'].first},
    ))['cards'];
    expect(combined[1]['actions'], isEmpty);
    expect(combined[2]['title'], contains('board, api'));
    Future<RowData> update(RowData button, String next) async => (await perform(
      'p92',
      button,
      values: {
        'Revision': next,
        'Internal': 'private notes',
        'Draft': 'public text',
      },
    ))['cards'].last;
    final action = combined[2]['actions'].first;
    await expectLater(update(action, 'Fixed'), throwsA(isA<Denied>()));
    final investigated = await update(action, 'Cause recognised');
    await expectLater(
      update(action, 'Cause recognised'),
      throwsA(isA<Denied>()),
    );
    expect((await serviceStatus(app, 0))['bulletins'], isEmpty);
    final observed = await update(investigated['actions'].first, 'Observation');
    final fixed = await update(observed['actions'].first, 'Fixed');
    expect(fixed['actions'].single['op'], 'publish');
    await expectLater(
      perform('p92', fixed['actions'].single, values: {'Confirmation': 'NO'}),
      throwsA(isA<Denied>()),
    );
    await perform(
      'p92',
      fixed['actions'].single,
      values: {'Confirmation': 'PUBLICATIONS'},
    );
    final status = await serviceStatus(app, 0);
    expect(status['bulletins'], hasLength(2));
    expect(status['bulletins'].first['published'], 'public text');
    expect(status['bulletins'].first['severity'], 'high');
    expect(jsonEncode(status), isNot(contains('private notes')));
    expect(jsonEncode(status), isNot(contains('writer')));
    expect(
      await app.db.rows("SELECT id FROM tasks WHERE title LIKE 'Follow-up%'"),
      hasLength(1),
    );
    expect(
      (await operation('p92', who: reviewer))['cards'].single['title'],
      contains('Administrator required'),
    );
  });

  test('Flutter pilot joins head-specific matrix evidence, blocks stale observations and marks missing reviews', () async {
    File('${checkout.path}/pubspec.yaml').writeAsStringSync(
      'name: softwarefactory\ndependencies: {flutter: {sdk: flutter}}\n',
    );
    await git(['add', 'pubspec.yaml']);
    await commit();
    final doc = await export();
    final head = doc['commit'];
    expect(
      (await operation('p97'))['cards'].single['title'],
      'Flutter app required',
    );
    app.board.projects[key]!['type'] = 'flutter-app';
    Future<void> put(String kind, String id, Object value) =>
        app.db.customStatement(
          'INSERT OR REPLACE INTO operations VALUES(?,?,?,?)',
          [key, kind, id, jsonEncode(value)],
        );
    Future<RowData> report() async => (await operation('p97'))['cards'].first;
    final card = await report();
    final targets = [
      for (final screen in ['compact', 'wide'])
        {'screen': screen, 'kind': 'Android', 'system': '14'},
    ];
    await put('matrix', head, {'test': 'widgets', 'rows': targets});
    for (final t in targets) {
      final id = t['screen']!;
      await put('deviceJob', orderHash([head, 'widgets', t]), {
        'commit': head,
        'state': 'passed',
        'device': id,
      });
      await put('device', id, {
        ...t,
        'tests': ['integration'],
      });
    }
    final result = await report();
    expect(
      result['export'],
      isNotNull,
      reason: jsonEncode([result, app.board.projects[key], doc['commit']]),
    );
    final checks = jsonDecode(result['export'])['checks'];
    expect(checks['Matrix Complete'], isTrue);
    expect(checks['Android detected'], isTrue);
    expect(checks['Multiple screen classes'], isTrue);
    expect(checks['Layout without findings'], isFalse);
    expect(checks['Independent decision'], isFalse);
    Future<RowData> record(RowData r) => perform(
      'p97',
      r['actions'].single,
      values: {
        'DeviceEvidence': 'Phone',
        'Handoff': 'Pending',
        'ImageComparison': 'Missing',
        'Assessment': 'Open',
      },
    );
    await expectLater(record(card), throwsA(isA<Denied>()));
    final note = (await record(result))['cards'].last;
    expect(jsonDecode(note['export'])['complete'], isFalse);
    await commit();
    expect((await report())['title'], 'Current app job missing');
  });

  test('operator manual filters diagnostics, protects identities and reopens blocked handovers', () async {
    await members();
    Future<List> page([String op = '', RowData values = const {}]) async =>
        (await operation('p99', op: op, fields: values))['cards'];
    Future<List> search(String platform) => page('guide_find', {
      'Diagnose': 'GRADLE',
      'Flutter': '2.0',
      'Platform': platform,
    });
    expect((await search('Web'))[1]['title'], 'No suitable guidance');
    const diagnostic = 'MissingPluginException example';
    final plugin = (await page('guide_find', {
      'Diagnose': diagnostic,
      'Platform': 'Web',
      'Flutter': '3.41',
    })).firstWhere((card) => card['title'].startsWith('plugin ·'));
    expect(plugin['url'], contains('handbook.md'));
    final feedback = plugin['actions'].single;
    final answer = await perform(
      'p99',
      feedback,
      values: {'Result': 'Solvent'},
    );
    expect(
      answer['cards'].any((card) => card['title'] == 'Recall · plugin'),
      isTrue,
    );
    expect(jsonEncode(answer), isNot(contains(diagnostic)));
    await expectLater(
      perform(
        'p99',
        feedback,
        values: {'revision': 'old', 'Result': 'Solvent'},
      ),
      throwsA(isA<Denied>()),
    );
    final help = (await search('Android'))[1];
    expect(help['lines'].first, 'Check SDK or timeliness');
    expect(help['url'], endsWith('#L13-L15'));
    final recall = help['actions'].single;
    await expectLater(
      perform('p99', recall, values: {'revision': '2', 'Result': 'Solvent'}),
      throwsA(isA<Denied>()),
    );
    await perform('p99', recall, values: {'Result': 'cancelled'});
    final second = await perform(
      'p99',
      recall,
      values: {'Result': 'Continue to be open'},
    );
    expect(jsonEncode(second), contains('Template for queries · gradle'));
    final steps = (await page())
        .where((c) => c['title'].startsWith('Manual · '))
        .map((c) => c['title'].substring(9));
    expect(steps, hasLength(7));
    Future<List> log(String step, [RowData extra = const {}]) => page('log', {
      'Step': step,
      'transfer by': 'other',
      'Observation': 'Clean profile',
      'Minutes': '12',
      'Responsible': 'writer',
      'Result': 'done',
      'Subsequent step': 'None',
      ...extra,
    });
    await expectLater(
      log('Review', {'transfer by': 'writer'}),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      log('Review', {'Minutes': '1441'}),
      throwsA(isA<Denied>()),
    );
    for (final step in steps) {
      await log(step);
    }
    expect((await page()).last['lines'].first, 'Steps logged');
    expect(
      (await log('Review', {'Result': 'blocked'})).last['lines'].first,
      'Open · Review',
    );
    expect(
      jsonEncode(await operation('p99', who: reviewer)),
      isNot(contains('Clean profile')),
    );
  });
  test('phase acceptance enforces age, commit, pilot independence, units and current decision', () async {
    final doc = await export();
    final head = doc['commit'], now = app.access.now();
    const proof = {
      'operator': 'Pat',
      'reviewer': 'Alex',
      'android': 'test',
      'screens': ['compact', 'wide'],
      'regression': 'old',
      'correction': 'fixed',
      'consumers': {'a': stableCandidate, 'b': stableCandidate},
      'rollback': 'undo',
      'installation': 'new',
      'blockedOrder': 'case',
      'recovery': 'restarted',
    };
    final phases = {
      for (var n = 61; n <= 99; n++)
        '$n': {
          'reference': 'proof',
          'at': now,
          'commit': head,
          'passed': true,
          if (n >= 97) 'pilot': proof,
        },
    };
    final raw = {
      'phases': phases,
      'base': {
        'profile': 'one',
        'commit': stableCandidate,
        'durationSeconds': 2,
        'cost': 5,
        'currency': 'EUR',
        'successRate': 1,
      },
      'current': {
        'profile': 'one',
        'commit': head,
        'durationSeconds': 1,
        'cost': 5,
        'currency': 'USD',
        'successRate': 2,
      },
    };
    final result = phaseReview(head, raw, now + 30 * 86400);
    expect(result['openIssues'], isEmpty);
    expect(result['changes']['cost'], 'Not comparable');
    expect(result['changes']['durationSeconds'], -1);
    expect(result['changes']['successRate'], 'Not comparable');
    expect(
      phaseReview(head, raw, now + 30 * 86400 + 1)['openIssues'],
      hasLength(39),
    );
    expect(phaseReview(head, raw, now - 1)['openIssues'], hasLength(39));
    final card = (await operation('p100'))['cards'].first;
    final load = card['actions'].first;
    Future<RowData> supply([RowData who = user]) async => (await perform(
      'p100',
      load,
      who: who,
      values: {'Enter JSON': jsonEncode(raw)},
    ))['cards'].first;
    Future<RowData> decide(RowData c) => perform(
      'p100',
      c['actions'].last,
      values: {
        'Decision': 'Approve',
        'Reason': 'Reviewed',
        'Risks': 'Low',
        'Rollback': 'Restore',
        'Priorities': 'Review',
      },
    );
    await expectLater(supply(reviewer), throwsA(isA<Denied>()));
    await expectLater(decide(card), throwsA(isA<Denied>()));
    final ready = await supply();
    phases['97']!['pilot'] = {...proof, 'reviewer': ' pat '};
    phases['98']!['pilot'] = {
      ...proof,
      'consumers': {'only': head},
    };
    phases['99']!['pilot'] = {...proof, 'installation': ''};
    final changed = await supply();
    expect(jsonDecode(changed['export'])['openIssues'], [140, 141, 142]);
    await expectLater(decide(ready), throwsA(isA<Denied>()));
    await expectLater(decide(changed), throwsA(isA<Denied>()));
    for (var n = 97; n <= 99; n++) {
      phases['$n']!['pilot'] = proof;
    }
    expect((await decide(await supply()))['cards'].last['title'], head);
    await commit();
    await expectLater(decide(ready), throwsA(isA<Denied>()));
  });
  test('restoring board decisions keeps external delivery receipts and fences late workers', () async {
    await app.access.bootstrap('writer', 'long temporary password');
    await export();
    await decide(await entry());
    await decide(await entry(), evidence: 'Verified in fixture');
    Future<void> add(String title) => app.db.write(
      () => app.board.change({'project': key, 'title': title}, user),
    );
    await add('Second');
    Future<List<RowData>> decisions() =>
        app.db.rows('SELECT * FROM order_decisions ORDER BY task,stage');
    final original = await decisions();
    expect(original, hasLength(2));
    final portable = await profileTransfer(
      app.db.file,
      Directory('${state.path}/portable'),
    );
    expect(portable['paused'], isTrue);
    expect(portable['imported']['work_orders'], 1);
    expect(portable['imported']['tasks'], 2);
    final queue = RunnerJournal(File('${state.path}/runner.sqlite3'));
    for (final id in (await app.board.graph()).keys) {
      queue.enqueue('$id', key, 'test');
    }
    RowData? claim(String worker, int now) =>
        queue.claim(worker, ['test'], [key], now, 5);
    final first = claim('a', 0)!, interrupted = claim('b', 0)!;
    final content = utf8.encode('report');
    final digest = sha256.convert(content).toString();
    expect(queue.deliver(first, 1, content, digest), 'accepted');
    final name = await snapshot(app.db.file, 'manual');
    await add('Unconfirmed');
    expect(await app.board.graph(), hasLength(3));
    await app.db.write(
      () => app.desktopStorage({
        'action': 'restore',
        'file': name,
        'confirm': true,
      }, user),
    );
    expect((await app.board.graph()).keys.toSet(), {1, 2});
    expect(await decisions(), original);
    final retry = claim('c', 6)!;
    expect(retry['job'], interrupted['job']);
    expect(retry['generation'], greaterThan(interrupted['generation']));
    expect(claim('d', 6), isNull);
    expect(queue.deliver(interrupted, 7, content, digest), 'quarantined');
    expect(
      queue.reconcile('a', [
        {...first, 'digest': digest},
      ], 7).single['status'],
      'acknowledged',
    );
  });

  group('Work order regression', () {
    final forbidden = throwsA(
      isA<Denied>().having((d) => d.status, 'status', 403),
    );
    final stale = throwsA(isA<Denied>().having((d) => d.status, 'status', 409));
    Future<void> changeTitle() => app.db.write(
      () => app.board.change({
        'id': 1,
        'revision': 1,
        'patch': {'title': 'New'},
      }, user),
    );
    Future<void> rejectDraft(RowData values) async {
      final draft = await request('orderPreview', extra: {'fields': values});
      expect(draft['errors'], isNotEmpty);
      expect(
        await request(
          'orderExport',
          extra: {'fields': values, 'preview': draft['document']['sha256']},
        ),
        contains('error'),
      );
    }

    test('test_missing_fields_blockers_and_missing_checkout', () async {
      final initial = await request('orderPreview', extra: {'fields': null});
      expect(initial['document']['scope'], 'Local');
      expect(initial['errors'].toString(), contains('Acceptance criteria'));
      await rejectDraft({...fields, 'criteria': ' '});
      final id = await app.db.write(
        () => app.board.change({
          'project': key,
          'title': 'Blocked',
          'dependsOn': [1],
        }, user),
      );
      final blocked = await request('orderPreview', extra: {'task': id});
      expect(blocked['errors'].toString(), contains('Blocked by #1'));
      await git([
        'remote',
        'set-url',
        'origin',
        'https://github.com/sample_apps/other.git',
      ]);
      expect(
        (await request('orderPreview'))['errors'].toString(),
        contains('Checkout'),
      );
      await rejectDraft(fields);
      expect(await app.db.rows('SELECT * FROM work_orders'), isEmpty);
    });
    test('test_desktop_cli_link_and_flutter_manifest', () async {
      final config = File('${state.path}/checkouts.json')
        ..writeAsStringSync('{}');
      expect(
        (await request('orderPreview'))['errors'].toString(),
        contains('Checkout'),
      );
      File('${state.path}/projects.json')
          .writeAsStringSync(jsonEncode({key: checkout.path}));
      expect((await export())['version'], 1);
      const project = 'demonested';
      await git([
        'remote',
        'set-url',
        'origin',
        'https://github.com/sample_apps/demonested.git',
      ]);
      config.writeAsStringSync(jsonEncode({project: checkout.path}));
      final id = await app.db.write(
        () => app.board.change({'project': project, 'title': 'Flutter'}, user),
      );
      Future<dynamic> errors() async => (await request(
        'orderPreview',
        extra: {'task': id, 'project': project},
      ))['errors'];
      expect((await errors()).toString(), contains('Checkout'));
      final spec = File('${checkout.path}/app/pubspec.yaml')
        ..createSync(recursive: true);
      for (final name in ['wrong', 'demonested']) {
        spec.writeAsStringSync(
          jsonEncode({
            'name': name,
            'dependencies': {
              'flutter': {'sdk': 'flutter'},
            },
          }),
        );
        expect(await errors(), name == 'wrong' ? isNotEmpty : isEmpty);
      }
    });
    test('test_changed_card_and_head', () async {
      final old = await request('orderPreview');
      await commit();
      expect(
        await request(
          'orderExport',
          extra: {'preview': old['document']['sha256']},
        ),
        contains('error'),
      );
      await export();
      await changeTitle();
      expect(await request('orderPreview'), contains('error'));
      final draft = await request('orderPreview', extra: {'revision': 2});
      expect(draft['changes'].toString(), contains('Title of the Card'));
      final saved = await request(
        'orderExport',
        extra: {'revision': 2, 'preview': draft['document']['sha256']},
      );
      expect(saved['document']['taskRevision'], 2);
    });
    test('test_source_and_permissions', () async {
      await app.db.customStatement(
        'INSERT INTO issue_links(task,repository_id,number,repository,fetched) VALUES (?,?,?,?,?)',
        [
          1,
          1000000001,
          78,
          'jonasermert/softwarefactory',
          '2026-01-01T10:00:00+00:00',
        ],
      );
      expect(
        (await request(
          'orderPreview',
          extra: {'fields': null},
        ))['document']['issue'],
        '78',
      );
      expect(
        (await request('orderPreview'))['errors'].toString(),
        contains('Source issue'),
      );
      await rejectDraft(fields);
      final doc = await export(values: {...fields, 'issue': '78'});
      final reader = {...reviewer, 'role': 'viewer'};
      await expectLater(request('orderPreview', who: reader), forbidden);
      expect(
        (await request(
          'orderRead',
          who: reader,
          extra: {'version': 1},
        ))['document'],
        doc,
      );
      await expectLater(
        request(
          'orderRead',
          who: reader,
          extra: {'version': 1, 'project': 'demobooks'},
        ),
        forbidden,
      );
    });
    test('test_plan_conflicts', () async {
      for (final (scope, reason) in [
        ('Markdown only', 'SDK'),
        ('README.md and code', 'code changes'),
      ]) {
        final doc = await export(
          values: {
            ...fields,
            'scope': scope,
            'limits': 'Documentation only',
            'tests': 'dart test',
          },
        );
        final saved = await request(
          'orderRead',
          extra: {'version': doc['version']},
        );
        expect(saved['plan']['conflicts'].toString(), contains(reason));
      }
    });
    test('test_concurrent_decisions', () async {
      await export();
      final row = await entry();
      Future<int> vote(String verdict) async {
        try {
          await decide(row, verdict: verdict);
          return 200;
        } on Denied catch (e) {
          return e.status;
        }
      }

      expect(
        await Future.wait([vote('approve'), vote('stop')]),
        unorderedEquals([200, 409]),
      );
      expect((await entry())['history'], hasLength(1));
      expect(await app.db.rows('SELECT * FROM order_decisions'), hasLength(1));
    });
    test('test_developer_cannot_decide', () async {
      await export();
      final dev = {...reviewer, 'role': 'developer'};
      expect((await entry(dev))['canDecide'], false);
      await expectLater(decide(await entry(dev), who: dev), forbidden);
    });
    test('test_no_project_no_order', () async {
      await export();
      final other = {...reviewer, 'projects': []};
      expect(
        (await app.approvals({
          'action': 'approvals',
        }, () async => other))['items'],
        isEmpty,
      );
      await expectLater(decide(await entry(), who: other), forbidden);
    });
    test('test_new_spec_changed_head_and_card_reject_old_tokens', () async {
      await export();
      final first = await entry();
      await decide(first, verdict: 'revise');
      await export(values: {...fields, 'criteria': 'Specification'});
      final second = await entry();
      expect(second['status'], 'pending');
      expect(second['changes'].first['after'], 'Specification');
      await expectLater(decide(first), stale);
      await commit();
      await expectLater(decide(second), stale);
      await export();
      final third = await entry();
      await changeTitle();
      await expectLater(decide(third), stale);
      expect((await entry())['status'], 'stale');
    });
    test(
      'test_existing_pilot_decision_remains_readable_and_separate',
      () async {
        final doc = await export();
        await Pilot(app).panel({'action': 'list'}, () async => user);
        await app.db.customStatement('INSERT INTO pilot_state VALUES(1,?)', [
          jsonEncode({
            'id': 'existing',
            'contract': 'Pilot',
            'checked': DateTime.now().millisecondsSinceEpoch ~/ 1000,
            'binding': 'fixture',
            'projects': [
              {
                'project': key,
                'after': [],
                'spec': doc['commit'],
                'head': doc['commit'],
                'status': 'spec-only',
              },
            ],
          }),
        ]);
        final pilot = Pilot(app);
        Future<RowData> list() =>
            pilot.panel({'action': 'list'}, () async => user);
        await pilot.panel({
          'project': key,
          'action': 'spec',
          'verdict': 'approve',
          'reason': 'Pilot tested',
          'revision': (await list())['revision'],
        }, () async => user);
        final pending = await entry();
        expect(pending['status'], 'pending');
        await decide(pending, verdict: 'stop');
        expect((await entry())['status'], 'stop');
        expect(
          (await list())['projects'].single['specDecision']['reason'],
          'Pilot tested',
        );
      },
    );
    test('test_renamed_author_and_self_review_are_denied', () async {
      await export();
      await app.db.audit('writer', 'rename-admin', 'renamed');
      final author = {...user, 'name': 'renamed'};
      await expectLater(decide(await entry(author), who: author), forbidden);
      await decide(await entry());
      final review = await entry(author);
      expect(review['stage'], 'review');
      await expectLater(
        decide(review, who: author, evidence: 'Own report'),
        forbidden,
      );
    });
    test('test_two_accounts_evidence_audit_and_backup', () async {
      await app.access.bootstrap('writer', 'only for local validation');
      final doc = await export();
      final own = await entry(user);
      expect(own['canDecide'], false);
      await decide(await entry());
      final review = await entry();
      await expectLater(decide(review), throwsFormatException);
      await decide(review, evidence: 'Unit suite passed');
      final audit = await app.db.rows(
        "SELECT target FROM audit WHERE action LIKE 'order.%'",
      );
      expect(audit, hasLength(2));
      for (final event in audit) {
        expect(event['target'], contains(doc['commit']));
        expect(event['target'], contains(doc['sha256']));
      }
      final saved = await app.db.write(
        () => app.backupRequest({'action': 'createBackup'}, user),
      );
      await commit();
      expect((await entry())['status'], 'stale');
      await export();
      expect((await entry())['history'], hasLength(2));
      await app.db.write(
        () => app.desktopStorage({
          'action': 'restore',
          'confirm': true,
          'file': saved['backups'].single['file'],
        }, user),
      );
      expect((await entry())['history'].first['evidence'], 'Unit suite passed');
      expect(await app.versionAt(1), doc);
    });
  });

  test('test_four_routes_without_execution_or_target_changes', () async {
    final doc = await export();
    Map<String, String> snapshotFiles() => {
      for (final f
          in checkout
              .listSync(recursive: true, followLinks: false)
              .whereType<File>())
        f.path: sha256.convert(f.readAsBytesSync()).toString(),
    };
    final before = snapshotFiles();
    for (final (project, scope, worker, check) in [
      ('demobutton', 'README.md', 'writer', 'Markdown and Links'),
      (
        'demobutton',
        'Widget lib/main.dart',
        'flutter-builder',
        'example · flutter test',
      ),
      ('dart-fixture', 'lib/main.dart', 'dart-builder', 'dart analyze'),
      (key, 'Login and permissions', 'security', 'Safety assessment'),
    ]) {
      final profile =
          app.board.projects[project] ??
          <String, dynamic>{
            'type': 'dart-package',
            'scope': 'Local',
            'name': 'fixture',
            'repository': 'sample_apps/DartFixture',
          };
      final raw = {
        ...doc,
        'project': project,
        'scope': scope,
        'repository': profile['repository'],
      }..remove('sha256');
      raw['sha256'] = orderHash(raw);
      final item = verifyOrder(raw, {project: profile});
      RowData simulate(bool installed) =>
          simulateOrder(item, profile, app.blueprint, hasSdk: (_) => installed);
      final absent = simulate(false), plan = absent['plan'];
      expect(absent['missingSdks'], plan['requiredSdks']);
      expect(plan['requiredSdks'].isNotEmpty, worker != 'writer');
      expect(plan['approved'], false);
      expect([for (final w in plan['workers']) w['name']], contains(worker));
      expect(plan['checks'].toString(), contains(check));
      for (final row in [...plan['workers'], ...plan['checks']]) {
        expect(row['reason'], isNotEmpty);
      }
      final routing = {...profile}
        ..removeWhere(
          (k, v) =>
              ['id', 'available', 'archived', 'private'].contains(k) ||
              k == 'directory' && v == '.',
        );
      expect(plan['profile']['sha256'], orderHash(routing));
      expect(simulate(true), {'plan': plan, 'missingSdks': []});
      expect(snapshotFiles(), before);
    }
  });
  test('test_revision_diff_cli_and_restore', () async {
    await app.access.bootstrap('writer', 'disposable order test');
    final first = await export();
    expect(await export(), first);
    final second = await export(values: {...fields, 'tests': 'Unit and UI'});
    expect(
      (await request('orderRead', extra: {'version': 1}))['document'],
      first,
    );
    final row = (await app.board.read(user))['tasks'].single;
    expect(row['order']['sha256'], second['sha256']);
    expect(
      (row['events'] as List).where((e) => e['kind'] == 'order'),
      hasLength(2),
    );
    final foreign = {...first, 'project': 'unknown'}..remove('sha256');
    foreign['sha256'] = orderHash(foreign);
    expect(
      () => verifyOrder(foreign, app.board.projects),
      throwsFormatException,
    );
    final saved = await app.db.write(
      () => app.backupRequest({'action': 'createBackup'}, user),
    );
    await export(values: {...fields, 'goal': 'v3'});
    expect((await app.versionAt(1))!['version'], 3);
    await app.db.write(
      () => app.desktopStorage({
        'action': 'restore',
        'confirm': true,
        'file': saved['backups'].single['file'],
      }, user),
    );
    expect((await app.board.read(user))['tasks'].single['order']['version'], 2);
    expect(await app.versionAt(1), second);
  });
  test('test_plan_matches_cli_and_keeps_saved_version', () async {
    const password = 'local disposable only';
    await app.access.bootstrap('writer', password);
    final first = await export();
    await export(values: {...fields, 'scope': 'Login and permissions'});
    final old = await request('orderRead', extra: {'version': 1});
    final file = File('${state.path}/export.json')
      ..writeAsStringSync(jsonEncode(first));
    expect(readOrderFile(root, state, file.path, plan: true, board: true), {
      'plan': old['plan'],
      'missingSdks': old['missingSdks'],
    });
    final post = await session();
    await post('login', {'name': 'writer', 'password': password});
    final remote = await post('overview', {
      'action': 'orderRead',
      'task': 1,
      'version': 1,
      'project': key,
    });
    expect(remote['plan'], old['plan']);
    expect(old['plan']['order']['sha256'], first['sha256']);
    expect(
      old['plan']['workers'],
      isNot(
        equals(
          (await request(
            'orderRead',
            extra: {'version': 2},
          ))['plan']['workers'],
        ),
      ),
    );
  });
  group('runner protocol', () {
    final token = 'a' * 43;
    final denial = throwsA(isA<Denied>());
    const caps = <String, dynamic>{
      'os': 'Linux',
      'arch': 'amd64',
      'slots': 1,
      'actions': gitChecks,
      'sdks': {'git': '2'},
    };
    late String id;
    Future<RowData> send(String op, [RowData extra = const {}]) =>
        app.nodeRequest({
          'project': key,
          'node': 'one',
          'token': token,
          'run': id,
          'op': op,
          ...extra,
        });
    Future<void> offer() async {
      await app.access.bootstrap("writer", "synthetic password only");
      id = await enqueue();
      for (final name in ['one', 'two']) {
        await store('machine', name, {
          ...caps,
          'project': key,
          'id': name,
          'name': name,
          'verified': true,
          'free': 1,
          'state': 'active',
          'seen': app.access.now(),
        });
        await store('pair', name, {
          'state': 'connected',
          'credential': sha256.convert(utf8.encode(token)).toString(),
        });
      }
      final cards =
          (await operation(
                'scheduling',
                op: 'target',
                ref: id,
                fields: {'System': 'Linux', 'Architecture': 'amd64'},
              ))['cards']
              as List;
      final selected = cards.singleWhere((c) => c['title'].startsWith('one'));
      await operation(
        'scheduling',
        op: 'offer',
        ref: id,
        fields: selected['actions'][0]['fixed'],
      );
    }

    Future<RowData> begin() async {
      await offer();
      final receipt = await send('claim');
      await send('begin', {'lease': receipt['lease']});
      return receipt;
    }

    test('expired invitations, reused codes and revoked credentials cannot authorize a worker', () async {
      id = 'b' * 32;
      await store('machine', 'one', {
        ...caps,
        'project': key,
        'id': 'one',
        'state': 'active',
        'name': 'one',
        'seen': 0,
        'free': 1,
        'verified': true,
      });
      final old = 'expired-secret';
      await store('pair', 'one', {
        'state': 'invited',
        'invitation': sha256.convert(utf8.encode(old)).toString(),
        'expires': app.access.now(),
      });
      await expectLater(send('accept', {'code': old}), denial);
      final invited = await operation('pairing', op: 'invite', ref: 'one');
      final code = invited['cards'].first['lines'].last;
      final response = await send('accept', {'code': code});
      await expectLater(send('accept', {'code': code}), denial);
      await expectLater(send('heartbeat', {'capabilities': caps}), denial);
      await operation(
        'pairing',
        op: 'confirm',
        ref: 'one',
        fields: {'mark': response['mark']},
      );
      expect(
        (await send('heartbeat', {'capabilities': caps}))['verified'],
        false,
      );
      await operation('pairing', op: 'revoke', ref: 'one');
      for (final op in ['heartbeat', 'claim', 'result']) {
        await expectLater(send(op), denial);
      }
      final audit = jsonEncode(
        await app.db.rows('SELECT actor,action,target FROM audit'),
      );
      for (final secret in [token, old, code]) {
        expect(audit.contains(secret), false);
      }
    });
    test('capabilities require a fresh authorized match and a free slot on all hosts', () {
      for (final (os, arch) in [
        ('Windows', 'amd64'),
        ('Darwin', 'arm64'),
        ('Linux', 'arm64'),
      ]) {
        final profile = nodeCapabilities({...caps, 'os': os, 'arch': arch});
        final req = {...profile, 'project': key};
        final node = {
          ...req,
          'state': 'active',
          'verified': true,
          'free': 1,
          'seen': 100,
        };
        expect(nodeReasons(node, req, 101), isEmpty);
        expect(nodeReasons(node, req, 400), isNotEmpty);
        for (final bad in [
          {'free': 0},
          {'project': 'other'},
          {'verified': false},
          {'state': 'paused'},
        ]) {
          expect(nodeReasons({...node, ...bad}, req, 101), isNotEmpty);
        }
      }
      final row = <String, dynamic>{};
      nodeHeartbeat(row, {}, 100);
      expect(nodeAdmission(row), isEmpty);
      expect(
        () => nodeHeartbeat(row, {'loadPercent': true}, 100),
        throwsA(isA<FormatException>()),
      );
    });
    test(
      'a claim race has a single winner and withdrawn approval blocks begin',
      () async {
        await offer();
        await expectLater(send('claim', {'node': 'two'}), denial);
        Future<RowData?> claim() async {
          try {
            return await send('claim');
          } on Denied {
            return null;
          }
        }

        final receipts = (await Future.wait([claim(), claim()])).nonNulls
            .toList();
        expect(receipts, hasLength(1));
        await app.db.customStatement(
          "DELETE FROM order_decisions WHERE stage='review'",
        );
        await expectLater(
          send('begin', {'lease': receipts.single['lease']}),
          denial,
        );
        expect((await job())['state'], 'leased');
      },
    );
    test('load hysteresis, clock skew and draining refuse work without cancelling existing leases', () async {
      await offer();
      Future<RowData> pulse(int load, [int delta = 0]) => send('heartbeat', {
        'capabilities': caps,
        'loadPercent': load,
        'sentAt': app.access.now() + delta,
      });
      await pulse(95);
      await pulse(79);
      await expectLater(send('claim'), denial);
      await pulse(70, 120);
      await expectLater(send('claim'), denial);
      await pulse(65);
      await expectLater(
        operation('machines', op: 'drain', ref: 'one', who: reviewer),
        denial,
      );
      await operation('machines', op: 'drain', ref: 'one');
      await expectLater(send('claim'), denial);
      await operation('machines', op: 'admit', ref: 'one');
      final lease = {'lease': (await send('claim'))['lease']};
      await send('begin', lease);
      await pulse(99);
      await operation('machines', op: 'drain', ref: 'one');
      expect((await send('sync', lease))['cancel'], false);
    });
    test(
      'retry requires stop proof, a fresh binding and a reviewed parent',
      () async {
        final receipt = await begin();
        final lease = {'lease': receipt['lease']};
        await operation('recovery', op: 'cancel', ref: id);
        expect((await send('sync', lease))['cancel'], true);
        await expectLater(
          operation(
            'recovery',
            op: 'retry',
            ref: id,
            fields: {'Reason': 'too early'},
          ),
          denial,
        );
        const event = {'op': 'stopped', 'reason': 'Process ended'};
        await send('stopped', {
          ...lease,
          ...event,
          'event': evidenceDigest(event),
        });
        await operation(
          'recovery',
          op: 'retry',
          ref: id,
          fields: {
            'Reason': 'Reviewed',
            'binding': evidenceDigest({'stop': 'Process ended'}),
          },
        );
        final jobs = (await app.db.rows(
          "SELECT body FROM operations WHERE kind='run'",
        )).map((e) => jsonDecode(e['body'])).toList();
        expect(jobs, hasLength(2));
        expect(jobs.singleWhere((e) => e['parent'] == id)['state'], 'waiting');
        expect(jobs.singleWhere((e) => e['id'] == id)['state'], 'cancelled');
      },
    );
    test('late result can be adopted once after a disconnect without duplicate billing', () async {
      final receipt = await begin();
      final packet = (await isolatedCheck(
        checkout,
        app.board.projects[key]!,
        'one',
        receipt,
      ))!;
      final profile = await machineProfile(checkout, 1);
      await store('machine', 'one', {
        ...profile,
        'project': key,
        'id': 'one',
        'name': 'one',
        'verified': true,
        'free': 0,
        'state': 'active',
        'seen': app.access.now(),
      });
      await store('run', id, {...await job(), 'until': 1});
      await operation('recovery');
      expect((await job())['state'], 'interrupted');
      final event = {'op': 'result', 'packet': packet};
      Future<RowData> transmit() => send('result', {
        ...event,
        'event': evidenceDigest(event),
        'lease': receipt['lease'],
      });
      await transmit();
      await transmit();
      expect((await job())['state'], 'interrupted');
      await operation(
        'recovery',
        op: 'adopt',
        ref: id,
        fields: {
          'binding': evidenceDigest(packet),
          'Reason': 'Evidence checked',
        },
      );
      await transmit();
      expect((await job())['state'], 'passed');
      final usage = await app.db.rows(
        "SELECT body FROM operations WHERE kind='usage'",
      );
      expect(jsonDecode(usage.single['body'])['reserved'], false);
    });
    test('two isolated commit checks ignore private files and reject altered bindings', () async {
      final a = await export();
      final file = File('${checkout.path}/demo.txt')
        ..writeAsStringSync('committed');
      await git(['add', 'demo.txt']);
      await commit();
      final b = await export();
      file.writeAsStringSync('private change');
      final info = await machineProfile(checkout, 1);
      Future<String> trial(RowData doc) async {
        final receipt = <String, dynamic>{
          'id': doc['sha256'].substring(0, 32),
          'head': doc['commit'],
          'sha': doc['sha256'],
          'checks': gitChecks,
          'node': 'one',
        };
        final packet = (await isolatedCheck(
          checkout,
          app.board.projects[key]!,
          'one',
          receipt,
        ))!;
        expect(verifyPacket(receipt, packet, info)['clean'], true);
        expect(
          () => verifyPacket({...receipt, 'node': 'wrong'}, packet, info),
          denial,
        );
        expect(
          () => verifyPacket(receipt, {...packet, 'sha256': '0' * 64}, info),
          denial,
        );
        return packet['report']['commit'];
      }

      expect(await Future.wait([trial(a), trial(b)]), [
        a['commit'],
        b['commit'],
      ]);
      expect(file.readAsStringSync(), 'private change');
    });
  });
  group('local runner parity', () {
    test('cancelled worker is interrupted on restart and cannot replay private steps', () async {
      final id = await enqueue();
      final initial = await job();
      final started = initial['created'];
      final running = <String, dynamic>{
        ...initial,
        'created': started - 2,
        'state': 'running',
        'started': started,
        'stepStart': started,
        'active': 'tree',
      };
      await store('run', id, running);
      await operation('queue', op: 'cancel', ref: id);
      expect((await job())['state'], 'cancelling');
      final cursor = (await operation('timeline'))['cursor'];
      await app.operations.recover();
      await app.operations.recover();
      expect((await job())['state'], 'interrupted');
      final replay = await operation('timeline', cursor: cursor);
      expect(replay['cards'], hasLength(1));
      expect(
        (await operation('timeline', cursor: replay['cursor']))['cards'],
        isEmpty,
      );
      final events = await app.db.rows(
        "SELECT body FROM operations WHERE kind='event'",
      );
      final steps = events
          .map((r) => jsonDecode(r['body']))
          .where((e) => e['step'] == 'tree');
      expect(steps.single['wait'], 2);
      await operation(
        'queue',
        op: 'close',
        ref: id,
        fields: {'Reason': 'No process active'},
      );
      expect((await job())['state'], 'cancelled');
      await store('run', id, {...running, 'active': '/home/private'});
      await expectLater(app.operations.recover(), throwsA(isA<Denied>()));
      expect(
        jsonEncode(await operation('timeline')),
        isNot(contains('/home/private')),
      );
    });

    test(
      'paid usage remains per currency and a second close cannot settle twice',
      () async {
        final id = await enqueue();
        await store('run', id, {
          ...await job(),
          'state': 'interrupted',
          'actual': 1,
        });
        await store('usage', id, {
          'reserved': true,
          'currency': 'EUR',
          'cents': 2,
          'seconds': 5,
        });
        await store('usage', 'other', {
          'reserved': false,
          'currency': 'USD',
          'cents': null,
          'seconds': 2,
        });
        await operation(
          'queue',
          op: 'close',
          ref: id,
          fields: {'Reason': 'Confirmed'},
        );
        await expectLater(
          operation('queue', op: 'close', ref: id, fields: {'Reason': 'Again'}),
          throwsA(isA<Denied>()),
        );
        final cards = (await operation('budgets'))['cards'] as List;
        expect(
          cards.firstWhere((r) => r['title'] == 'EUR')['lines'].first,
          'Booked and reserved · 0 s · 1 Cent · 0 unknown',
        );
        expect(
          cards.firstWhere((r) => r['title'] == 'USD')['lines'].first,
          'Booked and reserved · 2 s · 0 Cent · 1 unknown',
        );
      },
    );

    test('stability requires comparable completed runs and PR findings need comparable hosts', () async {
      final head = await app.checkoutHead(key);
      final sample = <String, dynamic>{
        'commit': head,
        'platform': 'Linux',
        'sdk': '3.0',
        'test': 'Widget',
        'run': 'one',
        'result': 'failed',
      };
      await store('test', 'a', sample);
      await store('test', 'b', sample);
      await store('test', 'c', {
        ...sample,
        'sdk': '4.0',
        'run': 'two',
        'result': 'passed',
      });
      await store('test', 'd', {
        ...sample,
        'run': 'three',
        'result': 'cancelled',
      });
      Future<String> title() async =>
          (await operation('stability'))['cards'].last['title'];
      expect(await title(), 'No comparable series of errors');
      await store('test', 'e', {...sample, 'run': 'four'});
      expect(await title(), 'Recurrent error · Widget');
      await store('test', 'f', {...sample, 'run': 'five', 'result': 'passed'});
      expect(await title(), 'Potentially unstable · Widget');
      final base = {
        'commit': 'a' * 40,
        'environment': 'linux',
        'run': 'one',
        'findings': ['old', 'keep'],
      };
      Future<List> compare(String host) async {
        final measured = await operation(
          'pr_quality',
          op: 'compare',
          fields: {
            'Measurements JSON': jsonEncode({
              'number': 17,
              'base': base,
              'head': {
                ...base,
                'commit': head,
                'environment': host,
                'findings': ['new', 'keep'],
              },
            }),
          },
        );
        return measured['cards'].last['lines'];
      }

      expect(
        await compare('linux'),
        containsAll([
          'New · new',
          'Fixed · old',
          'Unchanged · keep',
          'Open · Coverage missing',
        ]),
      );
      expect(
        await compare('mac'),
        contains('Open · Environments not comparable'),
      );
    });
  });
}
