import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory temp, dest;
  late File source;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('private profile ');
    addTearDown(() => temp.deleteSync(recursive: true));
    source = File('${temp.path}/board.sqlite');
    dest = Directory('${temp.path}/restore');
  });
  test('private SQLite copy includes committed WAL rows, excludes uncommitted changes and refuses reuse', () async {
    final db = sqlite3.open(source.path);
    addTearDown(db.close);
    db.execute(
      "PRAGMA journal_mode=WAL; CREATE TABLE items(id PRIMARY KEY, label TEXT); INSERT INTO items VALUES (1,'committed'); BEGIN IMMEDIATE; INSERT INTO items VALUES (2,'pending')",
    );
    expect(await restoreProfileCopy(source, dest), {
      'integrity': 'ok',
      'tables': ['items'],
    });
    final file = File('${dest.path}/profile.sqlite');
    final copy = sqlite3.open(file.path, mode: OpenMode.readOnly);
    addTearDown(copy.close);
    expect(copy.select('SELECT label FROM items').single['label'], 'committed');
    expect(db.select('SELECT * FROM items'), hasLength(2));
    await expectLater(restoreProfileCopy(source, dest), throwsA(isA<Denied>()));
    db.execute('ROLLBACK');
    expect(copy.select('PRAGMA integrity_check').single.values.single, 'ok');
  });
  test('unknown or damaged files do not create the destination', () async {
    source.writeAsStringSync('invalid');
    await expectLater(restoreProfileCopy(source, dest), throwsA(isA<Denied>()));
    source.writeAsStringSync('SQLite format 3\x00${'x' * 1024}');
    await expectLater(
      restoreProfileCopy(source, dest),
      throwsA(isA<Exception>()),
    );
    expect(dest.existsSync(), isFalse);
    expect(temp.listSync(), hasLength(1));
  });
}
