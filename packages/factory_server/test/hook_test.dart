import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  test('SQLite supports FTS5', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('CREATE VIRTUAL TABLE docs USING fts5(body)');
  });
}
