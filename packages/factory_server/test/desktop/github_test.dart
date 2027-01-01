import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:test/test.dart';

void main() {
  const key = 'softwarefactory', repo = 'jonasermert/softwarefactory';
  const id = 1000000001;
  const preview = {'project': key};
  const action = {
    ...preview,
    'action': 'importIssue',
    'confirm': true,
    'number': 78,
    'repositoryId': id,
    'title': 'Original',
  };
  const actor = <String, dynamic>{
    'sid': 1,
    'name': 'tester',
    'projects': [key],
    'role': 'developer',
  };
  late Dashboard app;
  late int now;
  late bool offline;
  late String name;
  Future<void> open({bool desktopMode = false}) async {
    final temp = Directory.systemTemp.createTempSync('issues-');
    addTearDown(() => temp.delete(recursive: true));
    now = 0;
    offline = false;
    name = repo;
    app = await Dashboard.open(
      Directory('../..'),
      temp,
      desktopMode: desktopMode,
      gitHubView: GitHubView(
        {
          key: {'repository': repo},
        },
        [key],
        {key: id},
        seconds: () => now,
        reader: (_) async {
          if (offline) throw const SocketException('private');
          return {
            'data': {
              'repository': {
                'databaseId': id,
                'nameWithOwner': name,
                'defaultBranchRef': null,
                'pullRequests': {'nodes': []},
                'issues': {
                  'nodes': [
                    {
                      'number': 78,
                      'title': 'Original',
                      'state': 'OPEN',
                      'updatedAt': '2026-01-01',
                    },
                  ],
                },
              },
            },
          };
        },
      ),
    );
    addTearDown(app.close);
  }

  Future<RowData> call(RowData data, [RowData who = actor]) =>
      app.githubRequest(data, () async => who);
  test(
    'restore both pre-link and linked boards without duplicate imports',
    () async {
      await open(desktopMode: true);
      final desktop = app;
      final folder = desktop.db.file.parent;
      const credentials = {
        'name': 'tester',
        'password': 'test password for storage',
      };
      await desktop.access.bootstrap('tester', credentials['password']!);
      Future<RowData> signIn() async {
        final token = await desktop.access.login(credentials);
        return desktop.access.current(token.token, null);
      }

      var admin = await signIn();
      await desktop.db.write(
        () => desktop.board.change({...preview, 'title': 'local'}, admin),
      );
      final old = await snapshot(desktop.db.file, 'manual');
      final path = p.join(folder.path, 'backups', old);
      File(p.setExtension(path, '.sha256')).deleteSync();
      final db = sqlite3.open(path);
      try {
        db.execute('DROP TABLE issue_links');
      } finally {
        db.close();
      }

      Future<void> importOnce() async {
        final result = await desktop.githubRequest(action, () async => admin);
        expect(result['taskId'], 2);
        final tasks = (await desktop.board.read(admin))['tasks'] as List;
        expect(tasks, hasLength(2));
        expect(tasks.singleWhere((t) => t['id'] == 2)['issue']['number'], 78);
      }

      await importOnce();
      final saved = await snapshot(desktop.db.file, 'manual');
      for (final name in [old, saved]) {
        await desktop.db.write(
          () => desktop.desktopStorage({
            'action': 'restore',
            'confirm': true,
            'file': name,
          }, admin),
        );
        admin = await signIn();
        final tasks = (await desktop.board.read(admin))['tasks'] as List;
        expect(tasks, hasLength(name == old ? 1 : 2));
        expect(
          tasks.singleWhere((t) => t['id'] == 1),
          isNot(contains('issue')),
        );
        await importOnce();
      }
    },
  );

  test(
    'confirmed preview, concurrent import, rename and local edits',
    () async {
      await open();
      expect((await call(preview))['repositoryId'], id);
      await expectLater(
        call({...action, 'confirm': false}),
        throwsFormatException,
      );
      for (final patch in [
        {'title': 'spoof'},
        {'repositoryId': 55},
        {'number': 777},
      ]) {
        expect(await call({...action, ...patch}), contains('error'));
      }
      expect(await app.board.graph(), isEmpty);
      final tasks = await Future.wait(List.generate(5, (_) => call(action)));
      expect(tasks, everyElement({'taskId': 1}));
      await app.db.write(
        () => app.board.change({
          'id': 1,
          'revision': 1,
          'patch': {'title': 'Local'},
        }, actor),
      );
      name = 'jonasermert/FactoryNew';
      now = 65;
      expect((await call(preview))['issues'].single['taskId'], 1);
      expect(await call(action), {'taskId': 1});
      final task = (await app.board.read(actor))['tasks'].single;
      expect(task['title'], 'Local');
      expect(task['issue']['repository'], name);
      expect(task['events'], hasLength(2));
      expect(
        await app.db.rows("SELECT * FROM audit WHERE action='task.issue'"),
        hasLength(1),
      );
    },
  );
  test('revocation, project scope, viewer and stale repository', () async {
    await open();
    final viewer = {...actor, 'role': 'viewer'};
    expect((await call(preview, viewer))['status'], 'ok');
    await expectLater(call(action, viewer), throwsA(isA<Denied>()));
    await expectLater(
      call(action, {...actor, 'projects': []}),
      throwsA(isA<Denied>()),
    );
    var count = 0;
    await expectLater(
      app.githubRequest(
        action,
        () async => ++count == 1 ? actor : {...actor, 'sid': 2},
      ),
      throwsA(isA<Denied>()),
    );
    expect(await app.board.graph(), isEmpty);
    await call(action);
    now = 60;
    offline = true;
    expect((await call(preview))['status'], 'stale');
    expect(await call(action), contains('error'));
    expect(
      (await app.board.read(actor))['tasks'].single['issue']['stale'],
      true,
    );
  });
}
