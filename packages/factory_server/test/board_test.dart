import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

Uint8List unhex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

void main() {
  late Directory temp;
  late String path;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('factory-state');
    path = '${temp.path}/board.sqlite3';
  });
  tearDown(() => temp.deleteSync(recursive: true));
  test('new profiles grant no access to group or other', () async {
    final profile = Directory('${temp.path}/nested');
    final db = await BoardStore.open(profile);
    addTearDown(db.close);
    if (!Platform.isWindows) {
      expect(profile.statSync().mode & 0x1ff, 0x1c0);
      expect(db.file.statSync().mode & 0x1ff, 0x180);
    }
  });
  test(
    'opening then immediately closing releases the database handle',
    () async {
      final store = await BoardStore.open(temp);
      await store.close();
      if (Platform.isLinux && Directory('/proc/self/fd').existsSync()) {
        for (final link in Directory(
          '/proc/self/fd',
        ).listSync(followLinks: false).whereType<Link>()) {
          String target;
          try {
            target = link.targetSync();
          } on FileSystemException {
            continue; // A transient descriptor may already have closed.
          }
          expect(target, isNot(store.file.resolveSymbolicLinksSync()));
        }
      }
      await store.file.delete();
      expect(store.file.existsSync(), isFalse);
    },
  );
  const login = {'name': 'tester', 'password': 'synthetic password only'};
  test('open the Python schema, authenticate a legacy verifier, preserve data and redact backups', () async {
    final fixture = jsonDecode(
      File('../../docs/contracts/board.json').readAsStringSync(),
    );
    final old = sqlite3.open(path);
    for (final statement in fixture['schema']) {
      old.execute(statement);
    }
    old.userVersion = fixture['version'];
    old.execute(
      'INSERT INTO tasks VALUES (?,?,?,?,?,?)',
      fixture['task'].cast<Object?>(),
    );
    old.execute(
      "INSERT INTO accounts VALUES ('tester','tester','admin','[]',1,?,?)",
      [for (final hash in fixture['credentials']) unhex(hash)],
    );
    old.execute(
      "INSERT INTO operations VALUES ('demo','pair','1','{}'),('demo','run','2','{}')",
    );
    old.close();
    final db = await BoardStore.open(temp);
    addTearDown(db.close);
    var now = 100;
    final access = Access(db, {'softwarefactory'}, clock: () => now);
    final session = await access.login(login);
    expect((await access.current(session.token, '1'))['role'], 'admin');
    await expectLater(
      access.current(session.token, '2'),
      throwsA(isA<Denied>()),
    );
    final name = await snapshot(db.file, 'manual');
    final file = File('${temp.path}/backups/$name');
    expect(
      File(file.path.replaceFirst(RegExp(r'\.sqlite3$'), '.sha256'))
          .readAsStringSync(),
      sha256.convert(file.readAsBytesSync()).toString(),
    );
    final copy = sqlite3.open(file.path, mode: OpenMode.readOnly);
    addTearDown(copy.close);
    expect(copy.select('SELECT * FROM sessions'), isEmpty);
    expect(copy.select('SELECT * FROM operations').single['kind'], 'run');
    expect(
      copy.select('SELECT * FROM tasks').single.values.toList(),
      fixture['task'],
    );
    expect(await db.rows('SELECT * FROM sessions'), hasLength(1));
    now += sessionLifetime;
    await expectLater(
      access.current(session.token, null),
      throwsA(isA<Denied>()),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'v0 upgrades once, backs up before ALTER and preserves other tables',
    () async {
      final old = sqlite3.open(path);
      old.execute(
        "CREATE TABLE tasks(id INTEGER PRIMARY KEY,project TEXT,title TEXT,state TEXT DEFAULT 'todo'); INSERT INTO tasks(project,title) VALUES('demo','kept'); CREATE TABLE extra(data); INSERT INTO extra VALUES('other')",
      );
      old.close();
      for (var i = 0; i < 2; i++) {
        final db = await BoardStore.open(temp);
        expect((await db.rows('SELECT * FROM tasks')).single['revision'], 1);
        expect(
          (await db.rows('SELECT * FROM task_events')).single['kind'],
          'migrated',
        );
        expect((await db.rows('SELECT * FROM extra')).single['data'], 'other');
        await db.close();
      }
      final saved = sqlite3.open(
        Directory('${temp.path}/backups').listSync().single.path,
        mode: OpenMode.readOnly,
      );
      addTearDown(saved.close);
      expect(saved.userVersion, 0);
      expect(saved.select('SELECT * FROM tasks').single['title'], 'kept');
    },
  );
  test('refuse a foreign profile without modifying or backing it up', () async {
    final foreign = sqlite3.open(path);
    foreign.execute('CREATE TABLE unrelated(id INTEGER PRIMARY KEY)');
    foreign.close();
    final live = File(path);
    final original = live.readAsBytesSync();

    await expectLater(BoardStore.open(temp), throwsFormatException);

    expect(live.readAsBytesSync(), original);
    expect(Directory('${temp.path}/backups').existsSync(), isFalse);
  });
  test('rollback failed ALTER and refuse unknown schemas', () async {
    final old = sqlite3.open(path);
    old.execute('CREATE TABLE tasks(id INTEGER PRIMARY KEY,details TEXT)');
    old.close();
    await expectLater(BoardStore.open(temp), throwsA(isA<SqliteException>()));
    final read = sqlite3.open(path);
    expect(read.select('PRAGMA table_info(tasks)').map((r) => r['name']), [
      'id',
      'details',
    ]);
    expect(read.userVersion, 0);
    read.userVersion = 2;
    read.close();
    await expectLater(BoardStore.open(temp), throwsFormatException);
    final check = sqlite3.open(path);
    expect(check.userVersion, 2);
    check.close();
  });
  test(
    'login failure persists and the per-account limit blocks authentication',
    () async {
      final db = await BoardStore.open(temp);
      addTearDown(db.close);
      final access = Access(db, {'demo'}, clock: () => 1500);
      await db.customStatement(
        "INSERT INTO accounts VALUES ('tester','tester','viewer','[]',0,zeroblob(16),zeroblob(64))",
      );
      for (var i = 0; i < 4; i++) {
        await db.customStatement("INSERT INTO failures VALUES ('tester',1499)");
      }
      await expectLater(
        access.login(login),
        throwsA(isA<Denied>().having((d) => d.status, 'invalid', 401)),
      );
      await expectLater(
        access.login(login),
        throwsA(isA<Denied>().having((d) => d.status, 'limited', 429)),
      );
      expect(
        (await db.rows('SELECT * FROM audit')).single['action'],
        'login.failed',
      );
    },
  );
}
