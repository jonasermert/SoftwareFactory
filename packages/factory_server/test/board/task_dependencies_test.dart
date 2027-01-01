import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory state;
  late Dashboard app;
  const actor = {'role': 'admin', 'name': 'admin'};
  final stale = throwsA(isA<Denied>().having((e) => e.status, 'status', 409));
  Future<int?> change(RowData data) =>
      app.db.write(() => app.board.change(data, actor));
  Future<int> add(
    String title, {
    String project = 'softwarefactory',
    List<int> dependencies = const [],
    int? parent,
  }) async => (await change({
    'title': title,
    'project': project,
    'dependsOn': dependencies,
    if (parent != null) 'parent': parent,
  }))!;
  Future<int?> edit(int id, int revision, RowData fields) =>
      change({'id': id, 'revision': revision, 'patch': fields});
  Future<RowData> row(int id) async =>
      ((await app.board.read(actor))['tasks'] as List).singleWhere(
        (r) => r['id'] == id,
      );
  Future<void> chain() async {
    await add('A');
    await add('B', dependencies: [1], parent: 1);
    await add('C', dependencies: [2]);
  }

  setUp(() async {
    state = Directory(
      Directory.systemTemp
          .createTempSync('card-graph-')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => state.deleteSync(recursive: true));
    app = await Dashboard.open(Directory('../..'), state, desktopMode: true);
    addTearDown(app.close);
  });
  test(
    'reopen and move preserve transitive blockers, running state and parent',
    () async {
      await chain();
      expect((await row(2))['blockers'], [1]);
      await expectLater(edit(2, 1, {'state': 'doing'}), throwsFormatException);
      await expectLater(
        change({'id': 2, 'from': 'todo', 'state': 'done'}),
        throwsFormatException,
      );
      await edit(1, 1, {'state': 'done'});
      expect((await row(2))['blocked'], false);
      expect((await row(3))['blocked'], true);
      await edit(2, 1, {'state': 'done'});
      await edit(3, 1, {'state': 'doing'});
      await edit(1, 2, {'state': 'todo'});
      expect((await row(2))['blocked'], true);
      expect((await row(3))['blockers'], [2]);
      expect((await row(3))['state'], 'doing');
      await expectLater(edit(3, 2, {'state': 'done'}), throwsFormatException);
      await edit(3, 2, {'state': 'todo'});
      await edit(2, 2, {'dependsOn': []});
      expect((await row(2))['parent'], 1);
      expect((await row(3))['blocked'], false);
    },
  );
  test(
    'invalid dependencies and parent scope leave all rows and events unchanged',
    () async {
      await chain();
      final other = await add('other', project: 'demobooks');
      final before = await app.board.read(actor);
      for (final ids in [
        [1],
        [3],
        [other],
        [999],
        [true],
        ['1'],
        null,
        [2, 2],
      ]) {
        await expectLater(
          edit(1, 1, {'dependsOn': ids}),
          throwsFormatException,
        );
      }
      for (final invalid in [
        () => add('bad', dependencies: [other]),
        () => add('duplicate', dependencies: [1, 1]),
        () => add('cross-project', parent: other),
        () => add('too deep', parent: 2),
        () => add('unknown', parent: 999),
      ]) {
        await expectLater(invalid(), throwsFormatException);
      }
      expect(await app.board.read(actor), before);
    },
  );
  test(
    'archived prerequisites must be complete and cannot be newly linked',
    () async {
      await chain();
      await expectLater(edit(1, 1, {'archived': true}), throwsFormatException);
      await edit(1, 1, {'state': 'done'});
      await edit(1, 2, {'archived': true});
      expect((await row(2))['blocked'], false);
      await expectLater(add('new', dependencies: [1]), throwsFormatException);
      await edit(1, 3, {'archived': false});
      await edit(1, 4, {'state': 'doing'});
      expect((await row(2))['blocked'], true);
    },
  );
  test(
    'opposite links and concurrent edits have one winner and stale edits fail',
    () async {
      await chain();
      await add('D');
      Future<bool> link(int id, int other) async {
        try {
          await edit(id, 1, {
            'dependsOn': [other],
          });
          return true;
        } on FormatException {
          return false;
        }
      }

      expect(
        (await Future.wait([link(4, 1), link(1, 4)])).where((ok) => ok),
        hasLength(1),
      );
      await edit(2, 1, {'dependsOn': []});
      await expectLater(
        edit(2, 1, {
          'dependsOn': [1],
        }),
        stale,
      );
      final id = await add('concurrent');
      Future<int> update(String title) async {
        try {
          await edit(id, 1, {'title': title});
          return 200;
        } on Denied catch (e) {
          return e.status;
        }
      }

      expect(
        await Future.wait([update('one'), update('two')]),
        unorderedEquals([200, 409]),
      );
      expect((await row(id))['revision'], 2);
    },
  );
  test('cyclic backup graph rejected before publication even when its digest matches', () async {
    await chain();
    await app.access.bootstrap('admin', 'local-test-password');
    final name = await snapshot(app.db.file, 'manual');
    final backup = File(p.join(state.path, 'backups', name));
    final db = sqlite3.open(backup.path);
    db.execute('UPDATE tasks SET details=? WHERE id=1', [
      jsonEncode({
        'dependsOn': [3],
      }),
    ]);
    db.close();
    final digest = sha256.convert(backup.readAsBytesSync()).toString();
    File(p.setExtension(backup.path, '.sha256')).writeAsStringSync(digest);
    final before = await app.board.read(actor);
    await expectLater(
      app.backupRequest({
        'action': 'probeBackup',
        'file': name,
        'sha256': digest,
      }, actor),
      throwsFormatException,
    );
    expect(await app.board.read(actor), before);
  });

  test('CLI and viewer share the graph and only the operator can clear a dependency', () async {
    await chain();
    final actions = TaskCommands(app.board);
    Future<dynamic> cli(List<String> cmd, {int expected = 0}) async {
      Object? data;
      final errors = <String>[];
      expect(
        await actions.run(cmd, (value) => data = value, errors.add),
        expected,
        reason: errors.join(),
      );
      return data;
    }

    expect(
      (await cli(['list', '--blocked']) as List).map((r) => r['id']),
      unorderedEquals([2, 3]),
    );
    await cli(['edit', '2', '--state', 'doing'], expected: 1);
    expect(
      (await cli(['edit', '2', '--clear-dependencies']))['blocked'],
      false,
    );
    expect((await cli(['edit', '2', '--depends-on', '1']))['blocked'], true);
    final desktop = DesktopSession(app);
    const password = 'local-test-password';
    Future<dynamic> send(
      String path,
      RowData body, {
      int expected = 200,
    }) async {
      final response = await desktop.dispatch(
        jsonEncode({'path': path, 'body': jsonEncode(body)}),
      );
      expect(response['status'], expected, reason: path);
      return response['body'];
    }

    await send('setup', {'name': 'admin', 'password': password});
    await send('account', {
      'action': 'create',
      'name': 'reader',
      'role': 'viewer',
      'projects': ['softwarefactory'],
      'password': password,
      'enabled': true,
    });
    await send('account', {'action': 'logout'});
    await send('login', {'name': 'reader', 'password': password});
    expect((await send('snapshot', {}))['tasks'].first['blockers'], [2]);
    await send('tasks', {
      'id': 2,
      'revision': 3,
      'patch': {'dependsOn': []},
    }, expected: 403);
  });
  test(
    'comments, unique labels and checklist survive archive and restore',
    () async {
      await add('example');
      await edit(1, 1, {
        'priority': 'critical',
        'agent': app.board.agents.first,
        'due': '2028-02-29',
        'category': 'UX',
        'labels': ['UI', 'UI'],
        'description': '**Test**',
        'checklist': [
          {'title': 'Control', 'done': true},
        ],
      });
      await change({'id': 1, 'revision': 2, 'comment': 'Good'});
      await edit(1, 3, {'archived': true});
      await expectLater(
        change({'id': 1, 'revision': 4, 'comment': 'locked'}),
        throwsFormatException,
      );
      await edit(1, 4, {'archived': false});
      final task = await row(1);
      expect(task['revision'], 5);
      expect(task['labels'], ['UI']);
      expect(task['events'][2]['message'], 'Good');
      expect(task['checklist'][0]['done'], true);
    },
  );
  test(
    'invalid fields are atomic and round-trip moves do not reset revisions',
    () async {
      await add('unchanged');
      for (final patch in <RowData>[
        {'due': '2026-02-29'},
        {'priority': 'now'},
        {'agent': 'unknown'},
        {
          'labels': [false],
        },
        {'category': 'x' * 51},
        {
          'checklist': [<String, dynamic>{}],
        },
        {'parent': 1},
        {'archived': 1},
        {'title': ' '},
      ]) {
        await expectLater(
          edit(1, 1, patch),
          throwsFormatException,
          reason: patch.toString(),
        );
      }
      expect((await row(1))['revision'], 1);
      expect((await row(1))['events'], hasLength(1));
      await change({'id': 1, 'from': 'todo', 'state': 'done'});
      await change({'id': 1, 'from': 'done', 'state': 'todo'});
      await expectLater(edit(1, 1, {'state': 'done'}), stale);
    },
  );
}
