// Ports tests/test_schema_snapshot.py using the public lab entry points.
import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/lab.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  dynamic result(int phase, Map<String, dynamic> input) =>
      (evaluateLab(phase, jsonEncode(input)) as Map)['result'];

  test(
    'an added index invalidates a proof even at the same schema version',
    () {
      final folder = Directory.systemTemp.createTempSync('snapshot ');
      addTearDown(() => folder.deleteSync(recursive: true));
      final file = File('${folder.path}/old.db');
      final db = sqlite3.open(file.path);
      addTearDown(db.close);
      db.execute(
        "CREATE TABLE notes(title TEXT UNIQUE); INSERT INTO notes VALUES('private row');",
      );
      final before = schemaSnapshot(file.path);
      db.execute('CREATE INDEX extra ON notes(title)');
      final after = schemaSnapshot(file.path);
      expect(jsonEncode([before, after]), isNot(contains('private row')));
      final diff = result(272, {'before': before, 'after': after});
      expect(diff['added'], ['index:extra']);
      expect(diff['removed'], isEmpty);
      expect(diff['changed'], isEmpty);
      expect(diff['versions'], [0, 0]);
      // Captured with scripts.schema_snapshot.digest on the same DDL.
      expect(
        diff['before'],
        '202024f15536b85641a1f2f278aca389eba2b33dada55e475cfa565cc508f936',
      );
      expect(
        diff['after'],
        '1f9118cdd21bd9ee693167ae89db13b4d9d4157dc3999de60e351cee3ad641dd',
      );
      final fixture = 'a' * 64;
      final proof = {
        'platform': 'web',
        'schema': diff['before'],
        'fixture': fixture,
        'source': 0,
        'ms': 1,
        'data': true,
        'rollback': true,
      };
      bool valid(Map schema, [Map patch = const {}]) => result(280, {
        'schema': schema,
        'fixture': fixture,
        'platforms': ['web'],
        'checks': [
          {...proof, ...patch},
        ],
      })['platforms']['web']['passed'];
      expect(valid(before), isTrue);
      expect(valid(after), isFalse);
      expect(valid(after, {'schema': diff['after']}), isTrue);
      for (final patch in [
        {'rollback': false},
        {'data': false},
        {'source': 1},
        {'fixture': 'b' * 64},
      ]) {
        expect(valid(before, patch), isFalse);
      }
      expect(
        db.select('SELECT title FROM notes').single['title'],
        'private row',
      );
    },
  );

  test(
    'foreign keys, empty titles, maximum lengths and nulls match the seed',
    () {
      final input = {
        'seed': {'schema': 'notes-v1', 'value': 10},
        'parents': 3,
        'children': 7,
      };
      final sample = result(274, input);
      expect(result(274, input), sample);
      expect(sample['foreignKeyErrors'], isEmpty);
      expect(sample['ids'], [0, 1, 2]);
      expect(sample['rows'], [
        [0, 2, ''],
        [1, 0, 'x' * 64],
        [2, 1, null],
        [3, 1, 'Exercise'],
        [4, 2, ''],
        [5, 0, 'x' * 64],
        [6, 0, null],
      ]);
    },
  );

  test('v1 and v2 copies upgrade to v3 without changing their sources', () {
    for (final count in [0, 1, 5, 500]) {
      expect(result(275, {'count': count}), {'same': true, 'rows': count});
    }
    for (final count in [-1, 501]) {
      expect(() => result(275, {'count': count}), throwsFormatException);
    }
  });
}
