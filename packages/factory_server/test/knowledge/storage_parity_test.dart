import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

// Exercise the real staging directory, SQLite copy, checksum and cleanup.
// Only the final publish fails, after the checksum is already visible.
final class _FullDiskFile implements File {
  _FullDiskFile(this.file);
  final File file;
  @override
  String get path => file.path;
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      file.open(mode: mode);
  @override
  Stream<List<int>> openRead([int? start, int? end]) =>
      file.openRead(start, end);
  @override
  Future<File> rename(String target) async {
    final checksum = File(p.setExtension(target, '.sha256'));
    expect(
      await checksum.readAsString(),
      sha256.convert(await file.readAsBytes()).toString(),
    );
    throw FileSystemException(
      'No space left',
      target,
      const OSError('ENOSPC', 28),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory state;
  setUp(() {
    state = Directory.systemTemp.createTempSync('storage-parity-');
    addTearDown(() => state.delete(recursive: true));
  });

  // tests/test_snapshot_space.py and tests/test_backup_quota.py
  test(
    'failed manual backup preserves existing data and allows a verified retry',
    () async {
      final source = File(p.join(state.path, 'board.sqlite3'));
      final db = sqlite3.open(source.path);
      try {
        db.execute('CREATE TABLE events(id INTEGER)');
        db.execute('INSERT INTO events VALUES(1)');
      } finally {
        db.close();
      }
      await snapshot(source, 'manual');
      Map<String, String> inventory() => {
        for (final entry in state.listSync(recursive: true))
          entry.path: entry is File
              ? sha256.convert(entry.readAsBytesSync()).toString()
              : 'directory',
      };
      final before = inventory();
      await expectLater(
        IOOverrides.runZoned(
          () => snapshot(source, 'manual'),
          createFile: (path) {
            final file = Zone.root.run(() => File(path));
            return p.basename(p.dirname(path)).startsWith('.snapshot-') &&
                    path.endsWith('.sqlite3')
                ? _FullDiskFile(file)
                : file;
          },
        ),
        throwsA(
          isA<FileSystemException>().having(
            (e) => e.osError?.errorCode,
            'ENOSPC',
            28,
          ),
        ),
      );
      expect(inventory(), before);
      final target = File(
        p.join(state.path, 'backups', await snapshot(source, 'manual')),
      );
      expect(
        File(p.setExtension(target.path, '.sha256')).readAsStringSync(),
        sha256.convert(target.readAsBytesSync()).toString(),
      );
      final view = sqlite3.open(target.path, mode: OpenMode.readOnly);
      try {
        expect(view.select('SELECT id FROM events').single['id'], 1);
      } finally {
        view.close();
      }
    },
  );

  test(
    'quota planning is read-only and ignores a newer corrupt copy',
    () async {
      final store = await BoardStore.open(state);
      addTearDown(store.close);
      final backups = Directory(p.join(state.path, 'backups'));
      final names = <String>[];
      for (final kind in ['daily', 'manual', 'daily', 'daily']) {
        final name = await snapshot(store.file, kind);
        names.add(name);
        final file = File(p.join(backups.path, name));
        if (names.length == 4) file.writeAsStringSync('damaged');
        file.setLastModifiedSync(DateTime.utc(2025, 1, names.length));
      }
      Map<String, String> contents() => {
        for (final file in backups.listSync().whereType<File>())
          file.path: sha256.convert(file.readAsBytesSync()).toString(),
      };
      final before = contents();
      final plan = await backupBudget(state, 0);
      expect(plan['keep'], names[2]);
      expect(plan['candidates'], [names.first]);
      expect(plan['shortfall'], greaterThan(0));
      expect(
        (await backupBudget(state, plan['totalBytes']))['candidates'],
        isEmpty,
      );
      expect(contents(), before);
    },
  );

  // tests/test_daily_budget.py and the seven-day desktop retention policy.
  group('desktop daily retention', () {
    late Dashboard app;
    late Directory backups;
    File backup(String name) => File(p.join(backups.path, name));
    setUp(() async {
      app = await Dashboard.open(Directory('../..'), state, desktopMode: true);
      addTearDown(app.close);
      await app.access.bootstrap('tester', 'test password for storage');
      backups = Directory(p.join(state.path, 'backups'));
    });
    test(
      'seven-copy rotation preserves a snapshot with an invalid manifest path',
      () async {
        final old = backup(await snapshot(app.db.file, 'daily'));
        old.setLastModifiedSync(DateTime.utc(2024));
        final manifest = File(p.setExtension(old.path, '.sha256'));
        manifest.deleteSync();
        final blocked = Directory(manifest.path)..createSync();
        for (var i = 0; i < 7; i++) {
          await snapshot(app.db.file, 'daily');
        }
        await app.daily();
        expect(old.existsSync(), isTrue);
        expect(blocked.existsSync(), isTrue);
        expect(app.backupWarning, isTrue);
        blocked.deleteSync();
        await app.daily();
        expect(old.existsSync(), isFalse);
        expect(app.backupWarning, isFalse);
      },
    );

    test(
      'invalid budgets never delete files or prevent a corrected retry',
      () async {
        final old = backup(await snapshot(app.db.file, 'daily'));
        old.setLastModifiedSync(DateTime.utc(2024));
        final manual = backup(await snapshot(app.db.file, 'manual'));
        final fresh = backup(await snapshot(app.db.file, 'daily'));
        final damaged = backup(await snapshot(app.db.file, 'daily'))
          ..writeAsStringSync('damaged');
        final before = backups.listSync().map((entry) => entry.path).toSet();
        for (final limit in ['-1', 'not-a-number']) {
          await app.daily(budget: limit);
          expect(app.backupWarning, isTrue);
          expect(backups.listSync().map((entry) => entry.path).toSet(), before);
        }
        await app.daily(budget: '1');
        expect(app.backupWarning, isTrue);
        expect(old.existsSync(), isFalse);
        expect(File(p.setExtension(old.path, '.sha256')).existsSync(), isFalse);
        for (final file in [manual, fresh, damaged]) {
          expect(file.existsSync(), isTrue);
        }
      },
    );
    test(
      'seven newer damaged daily copies cannot displace the last verified one',
      () async {
        final old = backup(await snapshot(app.db.file, 'daily'));
        old.setLastModifiedSync(DateTime.utc(2024));
        final manual = backup(await snapshot(app.db.file, 'manual'));
        final broken = <File>[];
        for (var i = 0; i < 7; i++) {
          broken.add(
            backup(await snapshot(app.db.file, 'daily'))
              ..writeAsStringSync('damaged'),
          );
        }
        await app.daily();
        expect(old.existsSync(), isTrue);
        expect(app.backupWarning, isTrue);
        expect(broken.every((file) => file.existsSync()), isTrue);
        final fresh = backup(await snapshot(app.db.file, 'daily'));
        fresh.setLastModifiedSync(
          DateTime.now().add(const Duration(minutes: 1)),
        );
        await app.daily();
        expect(app.backupWarning, isFalse);
        expect(old.existsSync(), isFalse);
        expect(fresh.existsSync(), isTrue);
        expect(manual.existsSync(), isTrue);
        expect(
          backups.listSync().where(
            (file) =>
                p.basename(file.path).startsWith('daily-') &&
                file.path.endsWith('.sqlite3'),
          ),
          hasLength(7),
        );
      },
    );
  });

  // tests/test_rename_admin.py
  group('administrator rename', () {
    late BoardStore db;
    late Access access;
    late String token;
    const password = 'local-test-password';
    Future<String> login(String name) async =>
        (await access.login({'name': name, 'password': password})).token;
    setUp(() async {
      db = await BoardStore.open(state);
      addTearDown(db.close);
      access = Access(db, {});
      await access.bootstrap('admin', password);
      token = await login('admin');
      await db.customStatement(
        "INSERT INTO board_views(owner,name,filters,revision,startup) VALUES('admin','Saved','{}',1,1)",
      );
    });
    test(
      'moves saved views, revokes prior sessions and records one audit event',
      () async {
        final other = await login('admin');
        await access.renameAdmin('admin', 'owner');
        await expectLater(login('admin'), throwsA(isA<Denied>()));
        final current = await login('owner');
        for (final old in [token, other]) {
          await expectLater(access.current(old, null), throwsA(isA<Denied>()));
        }
        final user = await access.current(current, null);
        expect(
          [user['name'], user['display'], user['role']],
          ['owner', 'owner', 'admin'],
        );
        expect(
          await db.rows(
            "SELECT actor,target FROM audit WHERE action='rename-admin'",
          ),
          [
            {'actor': 'admin', 'target': 'owner'},
          ],
        );
        expect(await db.rows('SELECT owner FROM board_views'), [
          {'owner': 'owner'},
        ]);
      },
    );
    test(
      'rejected renames leave accounts, views and active session intact',
      () async {
        await access.account(token, null, {
          'action': 'create',
          'name': 'owner',
          'role': 'viewer',
          'enabled': true,
          'projects': [],
          'password': password,
        });
        for (final (old, name) in [
          ('admin', 'owner'),
          ('owner', 'other'),
          ('admin', 'bad name'),
          ('admin', 'admin'),
        ]) {
          await expectLater(
            access.renameAdmin(old, name),
            throwsFormatException,
          );
          expect((await access.current(token, null))['name'], 'admin');
          expect(await db.rows('SELECT name FROM accounts ORDER BY name'), [
            {'name': 'admin'},
            {'name': 'owner'},
          ]);
          expect(await db.rows('SELECT owner FROM board_views'), [
            {'owner': 'admin'},
          ]);
          expect(
            await db.rows("SELECT id FROM audit WHERE action='rename-admin'"),
            isEmpty,
          );
        }
      },
    );
  });
}
