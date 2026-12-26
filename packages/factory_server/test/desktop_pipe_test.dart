import 'dart:io';

import 'package:factory_core/desktop_probe.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  final binary = Platform.environment['FACTORY_DART_BINARY'];
  const password = 'Local test password 123!';
  const admin = {'name': 'admin', 'password': password};
  const task = {'project': 'demobooks', 'title': 'Before'};
  const viewer = {'name': 'tester', 'password': password};
  group(
    'Dart desktop executable',
    () {
      late Directory state;
      late DesktopProbe pipe;
      late Future<void> Function() stop;
      late Directory backups;
      Future<void> start() async {
        final process = await DesktopProbe.launch(
          [binary!, 'desktop'],
          state,
          root: Directory('../..'),
        );
        var stopped = false;
        addTearDown(() async {
          if (!stopped) await process.close();
        });
        pipe = process;
        stop = () async {
          stopped = true;
          await process.close();
        };
      }

      setUp(() async {
        state = await Directory.systemTemp.createTemp('desktop protocol ');
        addTearDown(() => state.delete(recursive: true));
        backups = Directory(p.join(state.path, 'backups'));
      });
      Future<Map> storage(
        String action, {
        String? file,
        bool confirm = false,
        int status = 200,
      }) => pipe.expectStatus('storage', status, {
        'action': action,
        if (file != null) 'file': file,
        if (confirm) 'confirm': true,
      });

      test('bootstrap, logout, restart and persistence', () async {
        await start();
        expect((await pipe.expectStatus('snapshot', 401))['error'], 'setup');
        await pipe.expectStatus('setup', 400, {
          'name': 'admin',
          'password': 'short',
        });
        await pipe.call('setup', admin);
        await pipe.expectStatus('setup', 400, admin);
        final projects = (await pipe.call('snapshot'))['projects'] as List;
        expect(
          projects.map((row) => row['key']),
          containsAll(['demonested', 'demomeals', 'demobooks']),
        );
        await pipe.call('tasks', task);
        expect(
          (await pipe.call('account', {'action': 'logout'}))['signedOut'],
          true,
        );
        await pipe.expectStatus('tasks', 401, task);
        await stop();
        await start();
        expect((await pipe.expectStatus('snapshot', 401))['error'], 'login');
        await pipe.call('login', admin);
        expect(
          (await pipe.call('snapshot'))['tasks'].single['title'],
          'Before',
        );
      });
      test('viewer cannot escape scope or access storage', () async {
        await start();
        const version = {'action': 'version'};
        const status = {'action': 'securityStatus'};
        const setup = {'action': 'setupCheck'};
        await pipe.expectStatus('overview', 401, setup);
        await pipe.expectStatus('overview', 401, status);
        await pipe.expectStatus('updates', 401, version);
        await pipe.call('setup', admin);
        final diagnostics = await pipe.call('overview', setup);
        expect(diagnostics['host'], 'windows');
        expect(
          diagnostics['checks'].map((check) => check['id']),
          containsAll([
            'profile',
            'board',
            'reports',
            'backup',
            'checkout',
            'git',
            'flutter',
            'pubCache',
          ]),
        );
        expect(diagnostics.toString(), isNot(contains(state.path)));
        expect(diagnostics.toString(), isNot(contains(admin['name']!)));
        await pipe.expectStatus('overview', 400, {
          ...setup,
          'path': state.path,
        });
        final report = await pipe.call('overview', status);
        expect(report['rows'], isA<List>());
        expect(report['status'], isA<String>());
        expect(
          (await pipe.call('updates', version))['installed'],
          installedWindowsVersion(Directory('../..')),
        );
        await pipe.call('account', {
          ...viewer,
          'action': 'create',
          'role': 'viewer',
          'projects': ['demonested'],
          'enabled': true,
        });
        await pipe.call('account', {'action': 'logout'});
        await pipe.call('login', viewer);
        expect(
          (await pipe.call('snapshot'))['projects'].single['key'],
          'demonested',
        );
        await pipe.expectStatus('tasks', 403, {
          'project': 'demonested',
          'title': 'blocked',
        });
        await pipe.expectStatus('github', 403, {'project': 'demobooks'});
        await pipe.expectStatus('overview', 403, setup);
        for (final action in [
          'security',
          'securityRefresh',
          'securityStatus',
        ]) {
          final response = await pipe.expectStatus('overview', 403, {
            'action': action,
          });
          expect(response.containsKey('rows'), isFalse);
        }
        expect(
          (await pipe.call('snapshot')).containsKey('securityAlerts'),
          isFalse,
        );
        for (final action in ['version', 'status', 'check']) {
          final response = await pipe.expectStatus('updates', 403, {
            'action': action,
            if (action == 'check') 'previews': true,
          });
          expect(response.containsKey('installed'), isFalse);
          expect(response.containsKey('latest'), isFalse);
        }
        for (final action in ['status', 'backup']) {
          await storage(action, status: 403);
        }
        await pipe.expectStatus('../', 400);
        await pipe.expectStatus('unknown', 404);
      });
      test(
        'restore needs confirmation, drops sessions and supports undo',
        () async {
          await start();
          await storage('status', status: 401);
          await pipe.call('setup', admin);
          await pipe.call('snapshot');
          await pipe.call('snapshot');
          await pipe.call('tasks', task);
          final info = await storage('backup');
          expect(info['integrity'], true);
          expect(info['backups'], hasLength(2));
          final name = (info['backups'] as List).singleWhere(
            (r) => r['file'].startsWith('manual-'),
          )['file'];
          final copy = sqlite3.open(
            p.join(backups.path, name),
            mode: OpenMode.readOnly,
          );
          try {
            expect(copy.select('SELECT * FROM sessions'), isEmpty);
          } finally {
            copy.close();
          }
          await pipe.call('tasks', {...task, 'title': 'After'});
          await storage('restore', file: name, status: 400);
          await storage(
            'restore',
            file: '../$name',
            confirm: true,
            status: 400,
          );
          expect((await pipe.call('snapshot'))['tasks'], hasLength(2));
          final restored = await storage('restore', file: name, confirm: true);
          expect(restored['signedOut'], true);
          await pipe.expectStatus('snapshot', 401);
          await pipe.call('login', admin);
          expect(
            (await pipe.call('snapshot'))['tasks'].single['title'],
            'Before',
          );
          await storage('restore', file: restored['safety'], confirm: true);
          await pipe.call('login', admin);
          expect((await pipe.call('snapshot'))['tasks'], hasLength(2));
        },
      );
      test('reject malformed imports without partial replacement, then transfer a valid board', () async {
        await start();
        await pipe.call('setup', admin);
        await pipe.call('tasks', task);
        final other = await Dashboard.open(
          Directory('../..'),
          Directory(p.join(state.path, 'other')),
        );
        final path = other.db.file.path;
        try {
          await other.access.bootstrap('another', password);
          await other.db.customStatement(
            "INSERT INTO tasks(project,title) VALUES('demomeals','Import')",
          );
        } finally {
          await other.close();
        }
        final invalid = File(p.join(state.path, 'bad.sqlite3'))
          ..writeAsStringSync('invalid');
        await storage('import', file: invalid.path, confirm: true, status: 400);
        for (final sql in [
          'PRAGMA user_version=9',
          'CREATE TRIGGER unwanted AFTER DELETE ON tasks BEGIN SELECT 1; END',
          'ALTER TABLE accounts RENAME TO original; CREATE TABLE accounts AS SELECT * FROM original; INSERT INTO accounts SELECT * FROM original;',
        ]) {
          final file = File(path).copySync(invalid.path);
          final db = sqlite3.open(file.path);
          try {
            db.execute(sql);
          } finally {
            db.close();
          }
          await storage('import', file: file.path, confirm: true, status: 400);
          expect(
            (await pipe.call('snapshot'))['tasks'].single['title'],
            'Before',
          );
        }
        await storage('import', file: path, confirm: true);
        await pipe.expectStatus('login', 401, admin);
        await pipe.call('login', {'name': 'another', 'password': password});
        expect(
          (await pipe.call('snapshot'))['tasks'].single['title'],
          'Import',
        );
      });
      test('legacy rows are upgraded once and retained on restart', () async {
        final db = sqlite3.open(p.join(state.path, 'board.sqlite3'));
        try {
          db.execute(
            'CREATE TABLE tasks(id INTEGER PRIMARY KEY, project TEXT, title TEXT, state TEXT)',
          );
          db.execute("INSERT INTO tasks VALUES(1,'demobooks','Old','todo')");
        } finally {
          db.close();
        }
        await start();
        await pipe.call('setup', admin);
        expect((await pipe.call('snapshot'))['tasks'].single['revision'], 1);
        await stop();
        await start();
        await pipe.call('login', admin);
        expect((await pipe.call('snapshot'))['tasks'].single['title'], 'Old');
        expect(
          backups.listSync().where(
            (file) =>
                p.basename(file.path).startsWith('migration-') &&
                file.path.endsWith('.sqlite3'),
          ),
          hasLength(1),
        );
      });
      test(
        'retention trims daily backups without removing manual ones',
        () async {
          await start();
          await pipe.call('setup', admin);
          await storage('backup');
          for (var i = 1; i <= 9; i++) {
            File(
              p.join(backups.path, 'daily-2024010$i-000000-01234567.sqlite3'),
            ).createSync();
          }
          await pipe.call('snapshot');
          final names = backups
              .listSync()
              .map((file) => p.basename(file.path))
              .where((name) => name.endsWith('.sqlite3'));
          expect(
            names.where((name) => name.startsWith('daily-')),
            hasLength(7),
          );
          expect(
            names.where((name) => name.startsWith('manual-')),
            hasLength(1),
          );
        },
      );
    },
    skip: binary == null ? 'Requires the native Dart engine' : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
