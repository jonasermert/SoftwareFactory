part of '../../factory_server.dart';

String _readerName(String key) {
  _allowed(RegExp(r'^[a-zA-Z_][a-zA-Z0-9_]*$').hasMatch(key), 'identifier');
  return '"$key"';
}

List<RowData> _attemptReader(sql.Database db, RowData tables) {
  _allowed(tables.isNotEmpty, 'empty reader');
  final errors = <RowData>[];
  for (final entry in tables.entries) {
    final table = _readerName(entry.key);
    final columns = List<String>.from(entry.value);
    _allowed(columns.isNotEmpty, 'empty query');
    final names = columns.map(_readerName).join(',');
    final actual = db
        .select('PRAGMA table_info($table)')
        .map((row) => row['name'] as String)
        .toSet();
    final missing = columns.toSet().difference(actual).sorted();
    if (missing.isNotEmpty) {
      errors.add({'table': entry.key, 'missing': missing});
    } else {
      db.select('SELECT $names FROM $table LIMIT 1');
    }
  }
  return errors;
}

Future<RowData> probeSqliteReader(File source, RowData plan) async {
  Future<void> check() async {
    _allowed(
      _featureType(source.path) == FileSystemEntityType.file &&
          (await sha256.bind(source.openRead()).first).toString() ==
              plan['sha256'],
      'unapproved source',
    );
    for (final suffix in ['-wal', '-journal']) {
      _allowed(
        _featureType(source.path + suffix) == FileSystemEntityType.notFound,
        'use a closed backup',
      );
    }
  }

  await check();
  final db = _journal(source, sql.sqlite3.copyIntoMemory, readOnly: true);
  try {
    db.execute('PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON;');
    _check(db);
    final RowData tables = plan['reader'];
    var version = db.userVersion;
    _allowed(
      plan['start'] == version && _attemptReader(db, tables).isEmpty,
      'incompatible source',
    );
    final results = <RowData>[];
    for (final RowData step in plan['steps']) {
      _allowed(
        step['from'] == version &&
            step['to'] == version + 1 &&
            version < 0x7fffffff,
        'migration gap',
      );
      final table = _readerName(step['table']),
          column = _readerName(step['column']);
      db.execute('BEGIN');
      try {
        switch (step['action']) {
          case 'add':
            final type = step['type'];
            _allowed(
              ['TEXT', 'INTEGER', 'REAL', 'BLOB'].contains(type),
              'type',
            );
            db.execute('ALTER TABLE $table ADD COLUMN $column $type');
          case 'rename':
            final next = _readerName(step['new']);
            db.execute('ALTER TABLE $table RENAME COLUMN $column TO $next');
          case 'index':
            final index = _readerName(step['index']);
            db.execute('CREATE INDEX $index ON $table($column)');
          default:
            throw const Denied(400, 'unsupported migration');
        }
        db.userVersion = ++version;
        _check(db);
        results.add({
          'version': version,
          'readerErrors': _attemptReader(db, tables),
        });
        db.execute('COMMIT');
      } catch (_) {
        if (!db.autocommit) db.execute('ROLLBACK');
        rethrow;
      }
    }
    _allowed(version == plan['target'], 'version drift');
    await check();
    return {
      'start': plan['start'],
      'target': version,
      'steps': results,
      'compatible': results.every((r) => r['readerErrors'].isEmpty),
    };
  } finally {
    db.close();
  }
}

/// Report only byte ranges that contain at least five latest documents.
RowData workOrderSizes(File board) => _journal(board, (db) {
  _allowed(
    db
        .select(
          "SELECT 1 FROM sqlite_master WHERE type='table' AND name='work_orders'",
        )
        .isNotEmpty,
    'No contracts',
  );
  final counts = db.select('''
    WITH latest AS (
      SELECT task,MAX(version) AS version FROM work_orders GROUP BY task
    ), sizes AS (
      SELECT length(CAST(document AS BLOB)) AS n
      FROM work_orders JOIN latest USING(task,version)
    )
    SELECT CASE WHEN n<=1024 THEN '0-1 KiB'
                WHEN n<=8192 THEN '1-8 KiB'
                WHEN n<=65536 THEN '8-64 KiB'
                ELSE '>64 KiB' END AS bucket, COUNT(*) AS quantity
    FROM sizes WHERE n IS NOT NULL GROUP BY bucket HAVING COUNT(*)>=5
  ''');
  return <String, dynamic>{
    'unit': 'bytes',
    'minimumGroup': 5,
    'groups': {for (final row in counts) row['bucket']: row['quantity']},
  };
}, readOnly: true);
