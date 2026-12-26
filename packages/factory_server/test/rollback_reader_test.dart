import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_core/desktop_probe.dart';
import 'package:factory_reports/lab.dart';
import 'package:factory_server/factory_server.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

Future<T> _reference<T>(
  Directory state,
  Future<T> Function(DesktopProbe) use,
) async {
  final root = Directory('../..');
  final process = await DesktopProbe.launch(
    [Platform.isWindows ? 'python' : 'python3', '-B', '-m', 'scripts.desktop'],
    state,
    root: root,
    workingDirectory: root,
    timeout: const Duration(seconds: 25),
  );
  try {
    return await use(process);
  } finally {
    await process.close();
  }
}

void main() {
  test(
    'reference sprint tokens survive upgrade and expire on rollback edits',
    () async {
      final temp = await Directory.systemTemp.createTemp('desktop planning ');
      addTearDown(() => temp.delete(recursive: true));
      final live = await Directory('${temp.path}/legacy').create();
      final detached = await Directory('${temp.path}/copy').create();
      final exe = File(Platform.environment['FACTORY_DART_BINARY']!).absolute;
      const login = {'name': 'admin', 'password': 'disposable planning 123!'};
      const project = 'softwarefactory';
      const filters = {
        'project': project,
        'milestone': '1',
        'agent': '',
        'blocked': true,
        'priority': '',
        'search': 'Prüfung',
        'overdue': false,
        'archive': false,
        'sort': 'due',
      };
      Future<Map> board(DesktopProbe client) async {
        final data = await client.call('snapshot');
        return {
          for (final section in ['tasks', 'milestones', 'views'])
            section: data[section] as List,
        };
      }

      Map plan(Map data, int id) =>
          data['milestones'].singleWhere((m) => m['id'] == id);
      Map close(Map data, int id, [int? target]) => {
        'action': 'closeMilestone',
        'project': project,
        'milestone': id,
        'token': plan(data, id)['token'],
        'confirm': true,
        'target': target,
        'targetToken': target == null ? null : plan(data, target)['token'],
      };
      Future<Map> candidate(Future<Map> Function(DesktopProbe) use) async {
        final client = await DesktopProbe.launch(
          [exe.path, 'desktop'],
          detached,
          root: Directory('../..'),
        );
        try {
          await client.expectStatus('snapshot', 401);
          await client.call('login', login);
          return await use(client);
        } finally {
          await client.close();
        }
      }

      final initial = await _reference(live, (client) async {
        await client.call('setup', login);
        await client.call('tasks', {'project': project, 'title': 'Quelle'});
        final created = await client.call('tasks', {
          'project': project,
          'title': 'Prüfung',
          'dependsOn': [1],
        });
        for (final id in [1, 2]) {
          await client.call('tasks', {
            'action': 'saveMilestone',
            'project': project,
            'goal': 'Übergabe $id · 東京 🧪',
            'start': '2028-0$id-01',
            'end': '2028-0$id-27',
            'milestone': null,
            'token': null,
            'cards': [
              if (id == 1)
                for (final card in created['tasks'])
                  {'id': card['id'], 'revision': card['revision']},
            ],
          });
        }
        final saved = await client.call('tasks', {
          'action': 'saveView',
          'name': 'Mein Sprint',
          'filters': filters,
          'view': null,
          'revision': null,
        });
        final view = saved['views'].single;
        await client.call('tasks', {
          'action': 'defaultView',
          'view': view['id'],
          'revision': view['revision'],
        });
        return board(client);
      });
      expect(plan(initial, 1)['blocked'], 1);
      expect(initial['views'].single['filters'], filters);
      final source = File('${live.path}/board.sqlite3');
      final name = await snapshot(source, 'manual');
      final copy = File('${live.path}/backups/$name');
      final digests = {
        for (final file in [source, copy])
          file: sha256.convert(await file.readAsBytes()),
      };
      await copy.copy('${detached.path}/board.sqlite3');
      final transfer = close(initial, 1, 2);
      final upgraded = await candidate((client) async {
        expect(await board(client), initial);
        await client.call('tasks', transfer);
        final data = await board(client);
        expect(plan(data, 1)['closed'], true);
        expect(plan(data, 2)['pending'], [1, 2]);
        expect(plan(data, 2)['blocked'], 1);
        final view = data['views'].single;
        expect(view['startup'], isTrue);
        expect(view['reason'], 'closed');
        expect(view['filters'], isNull);
        return data;
      });
      final stale = close(upgraded, 2);
      final rolledBack = await _reference(detached, (client) async {
        await client.expectStatus('snapshot', 401);
        await client.call('login', login);
        expect(await board(client), upgraded);
        // Replay the acknowledged close without transferring the cards twice.
        await client.call('tasks', transfer);
        expect(await board(client), upgraded);
        final card = upgraded['tasks'].singleWhere((c) => c['id'] == 1);
        await client.call('tasks', {
          'id': 1,
          'revision': card['revision'],
          'patch': {'state': 'done'},
        });
        await client.expectStatus('tasks', 409, stale);
        return board(client);
      });
      expect(plan(rolledBack, 2)['blocked'], 0);
      expect(plan(rolledBack, 2)['pending'], [2]);
      final finalBoard = await candidate((client) async {
        expect(await board(client), rolledBack);
        await client.expectStatus('tasks', 409, stale);
        expect(await board(client), rolledBack);
        await client.call('tasks', close(rolledBack, 2));
        return board(client);
      });
      expect(plan(finalBoard, 2)['cards'], [1]);
      expect(
        finalBoard['tasks'].singleWhere((c) => c['id'] == 2)['milestone'],
        isNull,
      );
      for (final entry in digests.entries) {
        expect(sha256.convert(await entry.key.readAsBytes()), entry.value);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
    skip:
        Platform.environment['FACTORY_ENGINE_TEST'] != '1' ||
        Platform.environment['FACTORY_DART_BINARY'] == null,
  );
  test(
    "reference and compiled Dart retain each other's revisions across rollback",
    () async {
      final temp = await Directory.systemTemp.createTemp('desktop exchange ');
      addTearDown(() => temp.delete(recursive: true));
      final root = Directory('../..');
      final live = await Directory('${temp.path}/candidate').create();
      final detached = await Directory('${temp.path}/detached').create();
      final binary = File(Platform.environment['FACTORY_DART_BINARY']!)
          .absolute;
      final command = [binary.path, 'desktop'];
      Future<Map> card(DesktopProbe process) async =>
          (await process.call('snapshot'))['tasks'].single as Map;
      const entry = 'Größe prüfen 🧪';
      const comment = 'Erneut geöffnet · 東京';
      const login = {'name': 'admin', 'password': 'detached profile only 123!'};
      final original = await DesktopProbe.launch(command, live, root: root);
      late Map before;
      try {
        await original.call('setup', login);
        await original.call('tasks', {
          'project': 'softwarefactory',
          'title': 'Ångström',
          'labels': ['Köln', '東京'],
          'checklist': [
            {'title': entry, 'done': false},
          ],
        });
        before = await card(original);
        expect(before['revision'], 1);
        expect(before['events'], hasLength(1));
        await original.call('account', {'action': 'logout'});
      } finally {
        await original.close();
      }

      final current = File('${live.path}/board.sqlite3');
      final name = await snapshot(current, 'manual');
      final backup = File('${live.path}/backups/$name');
      final saved = sha256.convert(await backup.readAsBytes());
      final unchanged = sha256.convert(await current.readAsBytes());
      await backup.copy('${detached.path}/board.sqlite3');
      final stale = {
        'id': before['id'],
        'revision': 1,
        'patch': {'title': 'Stale'},
      };
      final returned = await _reference(detached, (process) async {
        await process.expectStatus('snapshot', 401);
        await process.call('login', login);
        expect(await card(process), before);
        await process.call('tasks', {
          'id': before['id'],
          'revision': 1,
          'comment': comment,
        });
        await process.expectStatus('tasks', 409, stale);
        final result = await card(process);
        expect(result['revision'], 2);
        expect(result['events'].first['message'], comment);
        expect(result['events'].last, before['events'].single);
        return result;
      });

      final resumed = await DesktopProbe.launch(command, detached, root: root);
      late Map after;
      try {
        await resumed.expectStatus('snapshot', 401);
        await resumed.call('login', login);
        expect(await card(resumed), returned);
        await resumed.expectStatus('tasks', 409, stale);
        await resumed.call('tasks', {
          'id': before['id'],
          'revision': 2,
          'patch': {
            'checklist': [
              {'title': entry, 'done': true},
            ],
          },
        });
        after = await card(resumed);
        expect(after['revision'], 3);
        expect(after['checklist'].single, {'title': entry, 'done': true});
        expect(after['title'], 'Ångström');
        expect(after['labels'], ['Köln', '東京']);
        expect(after['events'].skip(1), returned['events']);
      } finally {
        await resumed.close();
      }
      await _reference(detached, (process) async {
        await process.call('login', login);
        expect(await card(process), after);
      });
      expect(sha256.convert(await backup.readAsBytes()), saved);
      expect(sha256.convert(await current.readAsBytes()), unchanged);
    },
    timeout: const Timeout(Duration(minutes: 2)),
    skip:
        Platform.environment['FACTORY_ENGINE_TEST'] != '1' ||
        Platform.environment['FACTORY_DART_BINARY'] == null,
  );
  test('a rejected upgrade stops the next cohort and the previous desktop reads an isolated copy', () async {
    final temp = await Directory.systemTemp.createTemp('reader-rollback-');
    addTearDown(() => temp.delete(recursive: true));
    final root = Directory('../..').absolute;
    final live = Directory('${temp.path}/candidate');
    final app = await Dashboard.open(root, live, desktopMode: true);
    const credentials = {
      'name': 'tester',
      'password': 'disposable rollback test only',
    };
    late File backup;
    try {
      await app.access.bootstrap(
        credentials['name']!,
        credentials['password']!,
      );
      final token = await app.access.login(credentials);
      final actor = await app.access.current(token.token, null);
      await app.db.write(
        () => app.board.change({
          'project': 'softwarefactory',
          'title': 'Backup Köln',
        }, actor),
      );
      final name = await snapshot(app.db.file, 'manual');
      backup = File('${live.path}/backups/$name');
      await app.db.write(
        () => app.board.change({
          'project': 'softwarefactory',
          'title': 'Newer task',
        }, actor),
      );
    } finally {
      await app.close();
    }
    String digest(File file) =>
        sha256.convert(file.readAsBytesSync()).toString();
    // Reconstruct the reference schema before revision history was added.
    final previous = sqlite3.open(backup.path);
    previous.execute(
      'DROP TABLE task_events; ALTER TABLE tasks DROP COLUMN details; ALTER TABLE tasks DROP COLUMN revision; PRAGMA user_version=0',
    );
    previous.close();
    final saved = digest(backup);
    final current = digest(app.db.file);
    final future = await backup.copy('${temp.path}/future.sqlite3');
    final db = sqlite3.open(future.path);
    db.execute('PRAGMA user_version=99');
    db.close();
    final incompatible = digest(future);
    final measurements = <bool>[];
    for (final candidate in [backup, future]) {
      try {
        final upgrade = await profileDrill(candidate, digest(candidate));
        expect(upgrade['previous'], 0);
        expect(upgrade['current'], 1);
        expect(upgrade['unchanged'], true);
        measurements.add(false);
      } on Denied catch (error) {
        expect(error.reason, 'Unsupported board version');
        measurements.add(true);
      }
    }
    expect(measurements, [false, true]);
    final old = await Directory('${temp.path}/previous').create();
    await backup.copy('${old.path}/board.sqlite3');
    final tasks = await _reference(old, (process) async {
      await process.call('login', credentials);
      return (await process.call('snapshot'))['tasks'] as List;
    });
    expect(tasks.map((v) => v['title']), ['Backup Köln']);
    expect(digest(backup), saved);
    expect(digest(future), incompatible);
    expect(digest(app.db.file), current);
    const at = '2026-12-24T11:00:00Z';
    final decision = stagedDistribution({
      'now': '2026-12-24T12:00:00Z',
      'previous': 'reference',
      'build': 'dart',
      'schema': 1,
      'maxError': 0.25,
      'reader': {'build': 'reference', 'schema': 1, 'opened': tasks.isNotEmpty},
      'groups': [
        for (final group in ['pilot', 'next'])
          {
            'name': group,
            'channel': 'trial',
            'start': '2026-12-24T10:00:00Z',
            'expires': '2026-12-25T10:00:00Z',
            'minimum': 1,
            'hours': 0,
            'feedback': [
              if (group == 'pilot')
                for (final item in measurements.indexed)
                  {
                    'build': 'dart',
                    'channel': 'trial',
                    'at': at,
                    'session': 'trial-${item.$1}',
                    'journey': 'open',
                    'error': item.$2,
                  },
            ],
          },
      ],
    });
    expect(decision['groups'][0]['errorRate'], 0.5);
    expect(decision['groups'][0]['state'], 'stop');
    expect(decision['groups'][1]['state'], 'blocked');
    expect(decision['readerConfirmed'], true);
    expect(decision['release'], isNull);
  }, skip: Platform.environment['FACTORY_ENGINE_TEST'] != '1');
}
