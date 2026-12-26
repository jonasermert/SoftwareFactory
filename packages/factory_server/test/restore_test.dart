import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory state;
  late Dashboard app;
  late RowData actor;
  const password = 'test password for storage';
  const user = {'name': 'tester', 'password': password};
  setUp(() async {
    state = Directory.systemTemp.createTempSync('restore-');
    addTearDown(() => state.delete(recursive: true));
    app = await Dashboard.open(Directory('../..'), state, desktopMode: true);
    addTearDown(app.db.close);
    await app.access.bootstrap('tester', password);
    final token = await app.access.login(user);
    actor = await app.access.current(token.token, null);
    await app.db.write(
      () => app.board.change({
        'project': 'softwarefactory',
        'title': 'Original',
      }, actor),
    );
  });
  Future<RowData> desktop(String action, {RowData extra = const {}}) => app.db
      .write(() => app.desktopStorage({'action': action, ...extra}, actor));
  Future<RowData> probe(String file, String digest) => app.db.write(
    () => app.backupRequest({
      'action': 'probeBackup',
      'file': file,
      'sha256': digest,
    }, actor),
  );
  Future<void> mutate() => app.db.write(
    () => app.board.change({
      'id': 1,
      'revision': 1,
      'patch': {'title': 'Edited'},
    }, actor),
  );
  File file(String name) => File('${state.path}/backups/$name');
  test(
    'a checksum directory cannot turn a snapshot into a legacy backup',
    () async {
      final name = await snapshot(app.db.file, 'manual');
      final sidecar = File(
        file(name).path.replaceFirst(RegExp(r'\.sqlite3$'), '.sha256'),
      );
      final digest = sidecar.readAsStringSync();
      sidecar.deleteSync();
      final directory = Directory(sidecar.path)..createSync();
      await mutate();
      expect((await listBackups(state)).single['eligible'], isFalse);
      await expectLater(probe(name, digest), throwsFormatException);
      await expectLater(
        desktop('restore', extra: {'file': name, 'confirm': true}),
        throwsFormatException,
      );
      expect((await app.board.graph())[1]!['title'], 'Edited');
      expect(await app.db.rows('SELECT * FROM sessions'), hasLength(1));
      expect(await listBackups(state), hasLength(1));
      directory.deleteSync();
      final legacy = (await listBackups(state)).single;
      expect(legacy['legacy'], isTrue);
      expect(legacy['eligible'], isTrue);
      expect((await probe(name, digest))['report']['tasks'], 1);
    },
  );

  for (final budget in [null, '0']) {
    test(
      'rotation rehearses the retained board before deletion (budget $budget)',
      () async {
        final old = file(await snapshot(app.db.file, 'daily'));
        old.setLastModifiedSync(DateTime.utc(2024));
        final invalid = <File>[];
        // SQLite integrity and the checksum both pass. Only the restore
        // transaction checks the milestone date range.
        await app.db.customStatement(
          "INSERT INTO milestones VALUES(1,'softwarefactory','Test','2026-03-01','2026-02-01',1,0)",
        );
        for (var i = 0; i < (budget == null ? 7 : 1); i++) {
          invalid.add(file(await snapshot(app.db.file, 'daily')));
        }
        await app.db.customStatement('DELETE FROM milestones');
        final name = invalid.first.uri.pathSegments.last;
        final digest = sha256
            .convert(invalid.first.readAsBytesSync())
            .toString();
        await expectLater(probe(name, digest), throwsFormatException);
        await app.daily(budget: budget);
        expect(old.existsSync(), isTrue);
        expect(app.backupWarning, isTrue);
        expect(invalid.every((copy) => copy.existsSync()), isTrue);
        expect(
          state.listSync().where((f) => f.path.contains('.rehearsal-')),
          isEmpty,
        );
        expect(await app.db.rows('SELECT * FROM sessions'), hasLength(1));

        final fresh = file(await snapshot(app.db.file, 'daily'));
        fresh.setLastModifiedSync(
          DateTime.now().add(const Duration(minutes: 1)),
        );
        await app.daily(budget: budget);
        expect(old.existsSync(), isFalse);
        expect(fresh.existsSync(), isTrue);
      },
    );
  }

  test(
    'disposable rehearsal compares the rows and preserves the active board',
    () async {
      await app.db.write(
        () => app.board.change({
          'id': 1,
          'revision': 1,
          'comment': 'A note',
        }, actor),
      );
      final result = await app.db.write(
        () => app.backupRequest({'action': 'createBackup'}, actor),
      );
      final item = result['backups'].single;
      final report = (await probe(item['file'], item['sha256']))['report'];
      expect(report['tasks'], 1);
      expect(report['comments'], 1);
      expect(await app.db.rows('SELECT * FROM sessions'), hasLength(1));
      expect(
        state.listSync().where((f) => f.path.contains('.rehearsal-')),
        isEmpty,
      );
      await expectLater(probe(item['file'], '0' * 64), throwsFormatException);
      await expectLater(
        probe('../board.sqlite3', item['sha256']),
        throwsFormatException,
      );
      await expectLater(
        app.backupRequest({'action': 'backups'}, {...actor, 'role': 'viewer'}),
        throwsA(isA<Denied>()),
      );
    },
  );
  test('confirmed desktop restore retains safety copy and clears sessions and leases', () async {
    final manual = (await desktop('backup'))['backups'].single['file'];
    await mutate();
    await expectLater(
      desktop('restore', extra: {'file': manual}),
      throwsFormatException,
    );
    await app.db.customStatement('INSERT INTO operations VALUES(?,?,?,?)', [
      'softwarefactory',
      'run',
      'x',
      jsonEncode({'state': 'leased'}),
    ]);
    final restore = {'file': manual, 'confirm': true};
    await expectLater(
      desktop('restore', extra: restore),
      throwsFormatException,
    );
    expect((await app.board.graph())[1]!['title'], 'Edited');
    await app.db.customStatement("UPDATE operations SET body='{}'");
    final restored = await desktop('restore', extra: restore);
    expect(restored['signedOut'], true);
    expect(file(restored['safety']).existsSync(), true);
    expect((await app.board.graph())[1]!['title'], 'Original');
    for (final table in ['sessions', 'operations', 'failures'])
      expect(await app.db.rows('SELECT * FROM $table'), isEmpty);
    expect(
      await app.db.rows("SELECT * FROM audit WHERE action='desktop.restore'"),
      hasLength(1),
    );
    expect((await app.access.login(user)).sid, greaterThan(1));
  });
  test('malicious schema, invalid details, foreign keys and self-import leave the live board intact', () async {
    final manual = await snapshot(app.db.file, 'manual');
    await mutate();
    Future<RowData> importFile(String path) =>
        desktop('import', extra: {'confirm': true, 'file': path});
    await expectLater(
      importFile(app.db.file.absolute.path),
      throwsFormatException,
    );
    for (final statement in [
      'CREATE VIEW hidden AS SELECT * FROM accounts',
      "CREATE TRIGGER injection AFTER INSERT ON tasks BEGIN DELETE FROM accounts; END",
      'UPDATE accounts SET enabled=0',
      "UPDATE tasks SET details='{\"dependsOn\":[1]}'",
      "INSERT INTO task_events(task,kind,message) VALUES (9,'comment','orphan')",
      "INSERT INTO milestones VALUES(1,'softwarefactory','Test','2026-03-01','2026-02-01',1,0)",
    ]) {
      final copy = file(manual).copySync('${state.path}/input.db');
      final db = sqlite3.open(copy.path);
      try {
        db.execute('PRAGMA foreign_keys=OFF');
        db.execute(statement);
      } finally {
        db.close();
      }
      await expectLater(
        importFile(copy.path),
        throwsFormatException,
        reason: statement,
      );
      expect((await app.board.graph())[1]!['title'], 'Edited');
      expect(await app.db.rows('SELECT * FROM sessions'), hasLength(1));
    }
  });
  for (final suffix in ['-wal', '-journal']) {
    test(
      'a snapshot with a pending $suffix cannot displace the last sealed backup',
      () async {
        final original = await snapshot(app.db.file, 'daily');
        file(original).setLastModifiedSync(DateTime.utc(2024));
        final newer = await snapshot(app.db.file, 'daily');
        final copy = file(newer);
        final hash = sha256.convert(copy.readAsBytesSync()).toString();
        final side = File('${copy.path}$suffix')..writeAsStringSync('pending');
        await expectLater(probe(newer, hash), throwsFormatException);
        final plan = await backupBudget(state, 0);
        expect(plan['keep'], original);
        expect(plan['candidates'], isEmpty);
        final entries = await listBackups(state);
        expect(
          entries.singleWhere((r) => r['file'] == newer)['eligible'],
          false,
        );
        await app.daily(budget: '0');
        expect(file(original).existsSync(), true);
        expect(copy.existsSync(), true);
        expect(side.readAsStringSync(), 'pending');
        // Empty journal artifacts have no pending data.
        side.writeAsStringSync('');
        expect((await backupBudget(state, 0))['keep'], newer);
        expect((await probe(newer, hash))['report']['tasks'], 1);
      },
    );
  }

  test(
    'linked journal files disable the named snapshot without reading the target',
    () async {
      final name = await snapshot(app.db.file, 'daily');
      final copy = file(name);
      final hash = sha256.convert(copy.readAsBytesSync()).toString();
      final empty = File('${state.path}/empty')..createSync();
      Link('${copy.path}-journal').createSync(empty.path);
      await expectLater(probe(name, hash), throwsFormatException);
      await expectLater(profileDrill(copy, hash), throwsA(isA<Denied>()));
      expect((await listBackups(state)).single['eligible'], false);
      expect((await backupBudget(state, 0))['keep'], isNull);
      expect(empty.lengthSync(), 0);
    },
    skip: Platform.isWindows
        ? 'Requires permission to create symbolic links'
        : false,
  );

  test(
    'seven-copy rotation never unlinks a database with a pending journal',
    () async {
      final old = file(await snapshot(app.db.file, 'daily'));
      old.setLastModifiedSync(DateTime.utc(2024));
      final journal = File('${old.path}-journal')..writeAsStringSync('pending');
      for (var i = 0; i < 7; i++) {
        await snapshot(app.db.file, 'daily');
      }
      await app.daily();
      expect(app.backupWarning, isTrue);
      expect(old.existsSync(), isTrue);
      expect(journal.readAsStringSync(), 'pending');
      journal.deleteSync();
      await app.daily();
      expect(app.backupWarning, isFalse);
      expect(old.existsSync(), isFalse);
    },
  );

  test(
    'quota protects the newest valid daily, manual copies and corrupt evidence',
    () async {
      await desktop('backup');
      final oldest = await snapshot(app.db.file, 'daily');
      file(oldest).setLastModifiedSync(DateTime.utc(2025));
      final corrupt = await snapshot(app.db.file, 'daily');
      file(corrupt).writeAsStringSync('invalid');
      final fresh = await snapshot(app.db.file, 'daily');
      final plan = await backupBudget(state, 0);
      expect(plan['keep'], fresh);
      expect(plan['candidates'], [oldest]);
      expect(plan['shortfall'], greaterThan(0));
      await app.daily(budget: '0');
      expect(app.backupWarning, isTrue);
      expect(file(oldest).existsSync(), isFalse);
      expect(file(corrupt).existsSync(), isTrue);
      expect(
        (await listBackups(state))
            .where((e) => e['file'].startsWith('manual-')),
        hasLength(1),
      );
    },
  );
  test('external WAL imports preserve committed changes and drop operational secrets', () async {
    final path = file(await snapshot(app.db.file, 'manual'))
        .copySync('${state.path}/external.sqlite')
        .path;
    final db = sqlite3.open(path);
    try {
      db.execute('PRAGMA journal_mode=WAL');
      db.execute('PRAGMA wal_autocheckpoint=0');
      db.execute("UPDATE tasks SET title='Committed in WAL'");
      db.execute("INSERT INTO operations VALUES('demo','pair','1','{}')");
      expect(File('$path-wal').lengthSync(), greaterThan(0));
      final result = await desktop(
        'import',
        extra: {'confirm': true, 'file': path},
      );
      expect(result['signedOut'], true);
      expect((await app.board.graph())[1]!['title'], 'Committed in WAL');
      expect(await app.db.rows('SELECT * FROM operations'), isEmpty);
    } finally {
      db.close();
    }
  });
  test('a schema failure after the first upgrade statement preserves both input files', () async {
    final manual = file(await snapshot(app.db.file, 'manual'));
    final db = sqlite3.open(manual.path);
    try {
      // The old layout lacks revision but a prior, partial upgrade left
      // details in place. The second ALTER must fail on the disposable copy.
      db.execute(
        'DROP TABLE task_events; ALTER TABLE tasks DROP COLUMN revision; PRAGMA user_version=0',
      );
    } finally {
      db.close();
    }
    final source = manual.readAsBytesSync();
    final live = app.db.file.readAsBytesSync();
    await expectLater(
      profileDrill(
        manual,
        sha256.convert(source).toString(),
        live: app.db.file,
      ),
      throwsA(
        isA<SqliteException>().having(
          (e) => e.message,
          'message',
          contains('duplicate column name: details'),
        ),
      ),
    );
    expect(manual.readAsBytesSync(), source);
    expect(app.db.file.readAsBytesSync(), live);
  });

  test('legacy profile drill upgrades on a copy and counts changes without touching live data', () async {
    final manual = file(await snapshot(app.db.file, 'manual'));
    final db = sqlite3.open(manual.path);
    try {
      db.execute(
        'DROP TABLE task_events; ALTER TABLE tasks DROP COLUMN details; ALTER TABLE tasks DROP COLUMN revision; PRAGMA user_version=0',
      );
    } finally {
      db.close();
    }
    final source = manual.readAsBytesSync();
    final digest = sha256.convert(source).toString();
    await app.db.write(
      () => app.board.change({
        'project': 'softwarefactory',
        'title': 'Second',
      }, actor),
    );
    final live = app.db.file.readAsBytesSync();
    final report = await profileDrill(manual, digest, live: app.db.file);
    expect(report['previous'], 0);
    expect(report['current'], 1);
    expect(report['unchanged'], true);
    expect(report['counts'], {
      'tasks': 1,
      'task_events': 1,
      'work_orders': 0,
      'order_decisions': 0,
    });
    expect(report['missingFromBackup']['tasks'], 1);
    expect(report['reopenMs'], isNonNegative);
    expect(manual.readAsBytesSync(), source);
    expect(app.db.file.readAsBytesSync(), live);
    manual.writeAsStringSync('corrupt');
    await expectLater(profileDrill(manual, digest), throwsA(isA<Denied>()));
  });
  test(
    'reject extra unsealed bytes, virtual objects and newer databases',
    () async {
      final manual = file(await snapshot(app.db.file, 'manual'));
      String digest() => sha256.convert(manual.readAsBytesSync()).toString();
      expect(
        (await profileDrill(manual, digest()))['missingFromBackup'],
        isNull,
      );
      final wal = File('${manual.path}-wal')..writeAsStringSync('partial');
      await expectLater(profileDrill(manual, digest()), throwsA(isA<Denied>()));
      wal.deleteSync();
      for (final statement in [
        'CREATE TRIGGER injection AFTER INSERT ON tasks BEGIN DELETE FROM accounts; END',
        'DROP TRIGGER injection; PRAGMA user_version=5',
      ]) {
        final db = sqlite3.open(manual.path);
        try {
          db.execute(statement);
        } finally {
          db.close();
        }
        final before = digest();
        await expectLater(profileDrill(manual, before), throwsA(anything));
        expect(digest(), before);
      }
    },
  );
}
