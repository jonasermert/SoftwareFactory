import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  final root = Directory('../..');
  late Directory state;
  late File live, archive;
  String hash(File file) => sha256.convert(file.readAsBytesSync()).toString();
  File backup(String name) => File(p.join(state.path, 'backups', name));
  Future<RowData> restore({
    File? source,
    bool confirm = false,
    String? digest,
  }) => restoreOfflineBoard(
    root,
    state,
    p.basename((source ?? archive).path),
    digest ?? hash(source ?? archive),
    confirm: confirm,
  );
  setUp(() async {
    state = Directory(
      Directory.systemTemp
          .createTempSync('offline-board-')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => state.deleteSync(recursive: true));
    final app = await Dashboard.open(root, state, desktopMode: true);
    try {
      live = app.db.file;
      const user = {'name': 'operator', 'password': 'private-test-password'};
      await app.access.bootstrap(user['name']!, user['password']!);
      final login = await app.access.login(user);
      final actor = await app.access.current(login.token, null);
      await app.db.write(
        () => app.board.change({
          'project': 'softwarefactory',
          'title': 'private-title',
        }, actor),
      );
      await app.db.write(
        () => app.board.change({
          'id': 1,
          'revision': 1,
          'comment': 'private-comment',
        }, actor),
      );
      archive = backup(await snapshot(live, 'manual'));
      await app.db.write(
        () => app.board.change({
          'project': 'softwarefactory',
          'title': 'later',
        }, actor),
      );
    } finally {
      await app.close();
    }
  });

  test('rehearsal leaves live bytes unchanged and confirmation can be reversed with its safety snapshot', () async {
    final before = hash(live), original = hash(archive);
    final report = await restore();
    expect(report['tasks'], 1);
    expect(report['comments'], 1);
    expect(jsonEncode(report), isNot(contains('private-')));
    expect(hash(live), before);
    final restored = await restore(confirm: true);
    expect(restored['signedOut'], true);
    final db = sqlite3.open(live.path, mode: OpenMode.readOnly);
    try {
      expect(
        db.select('SELECT title FROM tasks').single['title'],
        'private-title',
      );
      expect(
        db
            .select("SELECT message FROM task_events WHERE kind='comment'")
            .single['message'],
        'private-comment',
      );
      expect(db.select('SELECT * FROM sessions'), isEmpty);
      expect(
        db
            .select("SELECT actor FROM audit WHERE action='desktop.restore'")
            .single['actor'],
        'offline-admin',
      );
    } finally {
      db.close();
    }
    final safety = backup(restored['safety']);
    expect(safety.existsSync(), true);
    expect((await restore(source: safety, confirm: true))['tasks'], 2);
    expect(hash(archive), original);
  });
  test('digest, source, schema and path checks run before touching the destination', () async {
    final before = hash(live);
    await expectLater(
      restore(digest: '0' * 64, confirm: true),
      throwsFormatException,
    );
    await expectLater(
      restoreOfflineBoard(
        root,
        state,
        '../board.sqlite3',
        hash(live),
        confirm: true,
      ),
      throwsFormatException,
    );
    final manifest = File(p.setExtension(archive.path, '.sha256'));
    manifest.writeAsStringSync('0' * 64);
    await expectLater(restore(confirm: true), throwsFormatException);
    manifest.deleteSync();
    final directory = Directory(manifest.path)..createSync();
    await expectLater(restore(confirm: true), throwsFormatException);
    expect(hash(live), before);
    directory.deleteSync();
    expect((await restore())['tasks'], 1);
    expect(hash(live), before);
    final old = sqlite3.open(live.path)..userVersion = 0;
    old.close();
    final legacy = hash(live);
    await expectLater(restore(confirm: true), throwsFormatException);
    expect(hash(live), legacy);
    live.deleteSync();
    await expectLater(restore(confirm: true), throwsFormatException);
    expect(live.existsSync(), isFalse);
  });
  test(
    'a leased job blocks offline replacement and preserves the original rows',
    () async {
      final local = sqlite3.open(live.path);
      local.execute('INSERT INTO operations VALUES(?,?,?,?)', [
        'softwarefactory',
        'run',
        'x',
        jsonEncode({'state': 'leased'}),
      ]);
      local.close();
      await expectLater(restore(confirm: true), throwsFormatException);
      final check = sqlite3.open(live.path, mode: OpenMode.readOnly);
      try {
        expect(check.select('SELECT * FROM tasks'), hasLength(2));
        expect(check.select('SELECT * FROM operations'), hasLength(1));
        expect(check.select('SELECT * FROM sessions'), hasLength(1));
      } finally {
        check.close();
      }
    },
  );
  test('a late constraint violation rolls back deletes and releases the write lock', () async {
    // A profile-specific constraint accepts the existing rows but rejects
    // the archived title. The insertion fails after deleting live rows.
    final old = sqlite3.open(live.path);
    old.execute("UPDATE tasks SET title='later' WHERE id=1");
    old.execute(
      "CREATE UNIQUE INDEX one_archive ON tasks(title) WHERE title='private-title'",
    );
    old.execute("UPDATE tasks SET title='private-title' WHERE id=2");
    old.close();
    final src = sqlite3.open(archive.path);
    src.execute(
      "INSERT INTO tasks(project,title,state,revision,details) VALUES('softwarefactory','private-title','todo',1,'{}')",
    );
    src.close();
    File(p.setExtension(archive.path, '.sha256'))
        .writeAsStringSync(hash(archive));
    expect((await restore())['tasks'], 2);
    await expectLater(restore(confirm: true), throwsA(isA<SqliteException>()));
    final db = sqlite3.open(live.path);
    try {
      db.execute('BEGIN IMMEDIATE');
      expect(
        db.select('SELECT title FROM tasks ORDER BY id').map((r) => r['title']),
        ['later', 'private-title'],
      );
      expect(db.select('SELECT * FROM sessions'), hasLength(1));
      expect(
        db.select("SELECT * FROM audit WHERE action='desktop.restore'"),
        isEmpty,
      );
      db.execute('ROLLBACK');
    } finally {
      db.close();
    }
  });
}
