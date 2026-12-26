import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const key = 'softwarefactory', password = 'local-test-password';
  const actor = {'role': 'admin', 'name': 'admin'};
  const filters = {
    'project': key,
    'priority': 'high',
    'sort': 'due',
    'overdue': false,
    'archive': false,
    'blocked': true,
    'agent': '',
    'search': '',
    'milestone': '',
  };
  final stale = throwsA(isA<Denied>().having((e) => e.status, 'status', 409));
  late Directory state;
  late Dashboard app;
  late DesktopSession client;

  Future<void> start() async {
    app = await Dashboard.open(Directory('../..'), state, desktopMode: true);
    client = DesktopSession(app);
  }

  setUp(() async {
    state = Directory.systemTemp.createTempSync('planning-');
    addTearDown(() => state.deleteSync(recursive: true));
    await start();
    addTearDown(() => app.close());
  });
  Future<RowData> send(
    String path, [
    RowData data = const {},
    int code = 200,
  ]) async {
    final reply = await client.dispatch(
      jsonEncode({'path': path, 'body': jsonEncode(data)}),
    );
    expect(reply['status'], code, reason: '$path ${data['action']}');
    return reply['body'];
  }

  Future<RowData> account(String name, String role, {bool revoke = false}) =>
      send('account', {
        'action': revoke ? 'update' : 'create',
        'name': name,
        'role': role,
        'projects': revoke ? [] : [key],
        'enabled': true,
        'password': password,
      });
  Future<RowData> login(String name, {bool setup = false}) =>
      send(setup ? 'setup' : 'login', {'name': name, 'password': password});
  Future<RowData> logout() => send('account', {'action': 'logout'});
  Future<RowData> create({String milestone = ''}) async =>
      (await send('tasks', {
        'action': 'saveView',
        'view': null,
        'revision': null,
        'name': 'My work',
        'filters': {...filters, 'milestone': milestone},
      }))['views'].first;
  Future<int?> change(RowData data) =>
      app.db.write(() => app.board.change(data, actor));
  Future<int> task(String title, [RowData values = const {}]) async =>
      (await change({'title': title, 'project': key, ...values}))!;
  Future<RowData> get(int id) async =>
      ((await app.board.read(actor))['milestones'] as List).singleWhere(
        (r) => r['id'] == id,
      );
  Future<int> plan({
    List<int> ids = const [],
    RowData? old,
    String start = '2028-02-29',
    String end = '2028-02-29',
    String project = key,
  }) async {
    final rows = await app.board.graph();
    return (await change({
      'action': 'saveMilestone',
      'milestone': old?['id'],
      'token': old?['token'],
      'project': project,
      'goal': 'Sprint',
      'start': start,
      'end': end,
      'cards': [
        for (final id in ids) {'id': id, 'revision': rows[id]!['revision']},
      ],
    }))!;
  }

  Future<RowData> closing(int id, [int? target]) async => {
    'action': 'closeMilestone',
    'project': key,
    'milestone': id,
    'confirm': true,
    'token': (await get(id))['token'],
    'target': target,
    'targetToken': target == null ? null : (await get(target))['token'],
  };
  Future<RowData> restore(String name) => app.db.write(
    () => app.desktopStorage({
      'action': 'restore',
      'file': name,
      'confirm': true,
    }, actor),
  );

  test('saved view text limits apply to names and searches without damaging the existing view', () async {
    await login('admin', setup: true);
    final name = 'e\u0301' * 30;
    final query = '🧪' * 200;
    RowData save(String title, String search, [Map? row]) => {
      'action': 'saveView',
      'name': title,
      'filters': {...filters, 'search': search},
      'view': row?['id'],
      'revision': row?['revision'],
    };
    final view = (await send('tasks', save(name, query)))['views'].single;
    expect(view['name'], name);
    expect(view['filters']['search'], query);
    for (final (title, search) in [
      ('$name!', query),
      ('My\u200Bview', query),
      (name, '$query!'),
      (name, 'one\u2028two'),
    ]) {
      await send('tasks', save(title, search, view), 400);
    }
    expect((await send('snapshot'))['views'].single, view);
  });
  test('task and sprint text limits count Unicode code points', () async {
    await login('admin', setup: true);
    String at(int limit) => '🧪' * (limit - 2) + 'e\u0301';
    final fields = {
      'title': at(140),
      'category': at(50),
      'description': at(6000),
      'checklist': [
        {'title': at(140), 'done': false},
      ],
    };
    final created = await send('tasks', {'project': key, ...fields});
    final card = created['tasks'].single;
    for (final entry in fields.entries) {
      expect(card[entry.key], entry.value);
    }
    final ref = {'id': card['id'], 'revision': card['revision']};
    for (final field in fields.keys) {
      await send('tasks', {
        ...ref,
        'patch': {
          field: field == 'checklist'
              ? [
                  {'title': '${at(140)}!', 'done': false},
                ]
              : '${fields[field]}!',
        },
      }, 400);
    }
    await send('tasks', {...ref, 'comment': '${at(2000)}!'}, 400);
    expect((await send('snapshot'))['tasks'].single, card);
    final commented = await send('tasks', {...ref, 'comment': at(2000)});
    expect(commented['tasks'].single['events'].first['message'], at(2000));
    final sprint = {
      'action': 'saveMilestone',
      'project': key,
      'milestone': null,
      'token': null,
      'start': '2028-02-29',
      'end': '2028-03-01',
      'cards': [],
    };
    await send('tasks', {...sprint, 'goal': '${at(140)}!'}, 400);
    final saved = await send('tasks', {...sprint, 'goal': ' ${at(140)} '});
    expect(saved['milestones'].single['goal'], at(140));
  });
  test('empty sprint, invalid periods, edit and cancelled close', () async {
    for (final date in ['2027-02-29', '2028-03-01', '20280229', '']) {
      await expectLater(plan(start: date), throwsFormatException);
    }
    final id = await plan();
    expect((await get(id))['total'], 0);
    await plan(old: await get(id), start: '2028-02-01');
    expect((await get(id))['revision'], 2);
    await expectLater(
      change({...await closing(id), 'confirm': false}),
      throwsFormatException,
    );
    expect((await get(id))['closed'], false);
    await change(await closing(id));
    expect((await get(id))['closed'], true);
  });

  test('duplicate close moves open cards once and preserves archived and completed assignments', () async {
    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    final a = await task('A', {'due': today}),
        b = await task('B', {
          'due': '2000-01-01',
          'dependsOn': [a],
        }),
        c = await task('C'),
        d = await task('D');
    final id = await plan(ids: [a, b, c, d]);
    await change({
      'id': c,
      'revision': 2,
      'patch': {'state': 'done'},
    });
    await change({
      'id': d,
      'revision': 2,
      'patch': {'archived': true},
    });
    final current = await get(id);
    expect(
      [
        for (final field in ['total', 'done', 'blocked', 'overdue', 'archived'])
          current[field],
      ],
      [3, 1, 1, 1, 1],
    );
    final dest = await plan(start: '2028-03-01', end: '2028-03-10');
    final data = await closing(id, dest);
    expect(await Future.wait([change(data), change(data)]), [id, id]);
    expect((await get(id))['cards'], [c, d]);
    expect((await get(dest))['cards'], [a, b]);
    expect((await get(dest))['blocked'], 1);
    expect(
      (await app.board.graph()).values.map((r) => r['revision']),
      everyElement(3),
    );
    await change(await closing(dest));
    expect((await get(dest))['cards'], isEmpty);
  });

  test(
    'assignment conflicts, cross-project and stale destination previews',
    () async {
      final card = await task('A'), id = await plan(ids: [card]);
      await expectLater(plan(ids: [card]), stale);
      await expectLater(
        plan(ids: [card], project: 'demobooks'),
        throwsFormatException,
      );
      await expectLater(
        change(await closing(id, await plan())),
        throwsFormatException,
      );
      final foreign = await plan(
        project: 'demobooks',
        start: '2028-03-01',
        end: '2028-03-01',
      );
      await expectLater(
        change(await closing(id, foreign)),
        throwsFormatException,
      );
      final preview = await closing(id);
      await change({'id': card, 'revision': 2, 'comment': 'changed'});
      await expectLater(change(preview), stale);
      expect((await get(id))['cards'], [card]);
    },
  );

  test(
    'desktop viewer and developer are limited to assigned projects',
    () async {
      await login('admin', setup: true);
      final id = await plan();
      await plan(project: 'demobooks');
      for (final role in ['viewer', 'developer']) {
        await account(role, role);
      }
      await logout();
      for (final role in ['viewer', 'developer']) {
        await login(role);
        expect((await send('snapshot'))['milestones'], [await get(id)]);
        await send('tasks', {
          ...await closing(id),
          'project': 'demobooks',
        }, 403);
        await send('tasks', await closing(id), role == 'viewer' ? 403 : 200);
        await logout();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('restoring an open sprint recovers the pending assignment', () async {
    await app.access.bootstrap('admin', password);
    final card = await task('Test'), id = await plan(ids: [card]);
    final file = await snapshot(app.db.file, 'manual');
    await change(await closing(id));
    await restore(file);
    expect((await get(id))['pending'], [card]);
    expect((await get(id))['closed'], false);
  });

  test(
    'private default survives restart and loses filter details on revocation',
    () async {
      await login('admin', setup: true);
      await account('reader', 'viewer');
      final first = await create();
      await logout();
      await login('reader');
      expect((await send('snapshot'))['views'], isEmpty);
      await send('tasks', {
        'action': 'deleteView',
        'view': first['id'],
        'revision': 1,
      }, 409);
      await send('tasks', {
        'action': 'saveView',
        'view': null,
        'revision': null,
        'name': 'foreign',
        'filters': {...filters, 'project': 'demobooks'},
      }, 400);
      final view = await create();
      await send('tasks', {
        'action': 'defaultView',
        'view': view['id'],
        'revision': 1,
      });
      await app.close();
      await start();
      await login('reader');
      final row = (await send('snapshot'))['views'].single;
      expect(row['startup'], true);
      expect(row['filters'], filters);
      await logout();
      await login('admin');
      await account('reader', 'viewer', revoke: true);
      await logout();
      await login('reader');
      final data = await send('tasks', {
        'action': 'openView',
        'view': view['id'],
      });
      expect(data['views'].first['reason'], 'project');
      expect(data['views'].first['filters'], isNull);
      expect(data['tasks'], isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'views report closed milestones while returning current task rows',
    () async {
      await login('admin', setup: true);
      final id = await plan();
      final view = await create(milestone: '$id');
      await change(await closing(id));
      await task('Later');
      final result = await send('tasks', {
        'action': 'openView',
        'view': view['id'],
      });
      expect(result['views'].first['reason'], 'closed');
      expect(result['tasks'].first['title'], 'Later');
    },
  );

  test('views reject forged owners, embedded rows and stale revisions, and survive backup', () async {
    await login('admin', setup: true);
    final view = await create();
    final args = {
      'action': 'saveView',
      'view': view['id'],
      'revision': 1,
      'name': 'Current',
      'filters': {...filters, 'sort': 'priority'},
    };
    await send('tasks', {
      ...args,
      'filters': {
        ...filters,
        'tasks': [
          {'title': 'copy'},
        ],
      },
    }, 400);
    await send('tasks', {...args, 'owner': 'reader'}, 400);
    await send('tasks', args);
    await send('tasks', args, 409);
    final name = await snapshot(app.db.file, 'manual');
    expect(
      (await send('tasks', {
        'action': 'deleteView',
        'view': view['id'],
        'revision': 2,
      }))['views'],
      isEmpty,
    );
    await restore(name);
    await login('admin');
    expect((await send('snapshot'))['views'].first['name'], 'Current');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
