import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late File file;
  late Map<String, dynamic> plan;
  String hash() => sha256.convert(file.readAsBytesSync()).toString();
  setUp(() {
    final root = Directory(
      Directory.systemTemp.createTempSync('reader-').resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.deleteSync(recursive: true));
    file = File(p.join(root.path, 'notes.db'));
    final db = sqlite3.open(file.path);
    try {
      db.execute(
        "CREATE TABLE notes(title TEXT); INSERT INTO notes VALUES('private'); PRAGMA user_version=1;",
      );
    } finally {
      db.close();
    }
    plan = {
      'start': 1,
      'target': 3,
      'reader': {
        'notes': ['title'],
      },
      'sha256': hash(),
      'steps': <Map<String, dynamic>>[
        {
          'from': 1,
          'to': 2,
          'action': 'add',
          'table': 'notes',
          'column': 'id',
          'type': 'INTEGER',
        },
        {
          'from': 2,
          'to': 3,
          'action': 'index',
          'table': 'notes',
          'column': 'id',
          'index': 'notes_id',
        },
      ],
    };
  });
  test(
    'verify the previous reader after each migration and leave source intact',
    () async {
      final result = await probeSqliteReader(file, plan);
      expect(result['compatible'], true);
      expect(result['steps'], [
        for (final v in [2, 3]) {'version': v, 'readerErrors': []},
      ]);
      plan['steps'][1] = {
        'from': 2,
        'to': 3,
        'action': 'rename',
        'table': 'notes',
        'column': 'title',
        'new': 'label',
      };
      final broken = await probeSqliteReader(file, plan);
      expect(broken['compatible'], false);
      expect(broken['steps'].last['readerErrors'], [
        {
          'table': 'notes',
          'missing': ['title'],
        },
      ]);
      expect(jsonEncode(broken), isNot(contains('private')));
      expect(hash(), plan['sha256']);
    },
  );
  test(
    'reject stale evidence, arbitrary commands and missing inputs',
    () async {
      for (final changes in <Map<String, dynamic>>[
        {'start': 2},
        {'target': 4},
        {'sha256': '0' * 64},
        {
          'reader': {
            'notes': ['unknown'],
          },
        },
        {
          'reader': {'notes': []},
        },
        for (final step in <Map<String, dynamic>>[
          {'column': 'title; DROP TABLE notes'},
          {'type': 'INTEGER UNIQUE'},
          {'action': 'drop'},
          {'to': 3},
        ])
          {
            'steps': [
              {...plan['steps'][0] as Map<String, dynamic>, ...step},
            ],
          },
      ]) {
        await expectLater(
          probeSqliteReader(file, {...plan, ...changes}),
          throwsA(isA<Denied>()),
        );
        expect(hash(), plan['sha256']);
      }
      File('${file.path}-wal').createSync();
      await expectLater(probeSqliteReader(file, plan), throwsA(isA<Denied>()));
    },
  );
  test('latest order bytes only, small groups suppressed without writes', () {
    final db = sqlite3.open(file.path);
    try {
      db.execute(
        'CREATE TABLE work_orders(task INTEGER, version INTEGER, document TEXT)',
      );
      for (var i = 0; i < 9; i++) {
        db.execute("INSERT INTO work_orders VALUES(?,1,'private')", [i]);
        if (i < 5)
          db.execute('INSERT INTO work_orders VALUES(?,2,?)', [i, 'ü' * 513]);
      }
    } finally {
      db.close();
    }
    final before = hash();
    expect(workOrderSizes(file), {
      'unit': 'bytes',
      'minimumGroup': 5,
      'groups': {'1-8 KiB': 5},
    });
    expect(hash(), before);
  });
  test('missing order store stays absent', () {
    final absent = File(p.join(file.parent.path, 'absent.db'));
    expect(() => workOrderSizes(absent), throwsA(anything));
    expect(absent.existsSync(), isFalse);
    expect(() => workOrderSizes(file), throwsA(isA<Denied>()));
  });
}
