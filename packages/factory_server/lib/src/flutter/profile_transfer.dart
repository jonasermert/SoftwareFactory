part of '../../factory_server.dart';

const _moveTables = [
  'tasks',
  'work_orders',
  'task_events',
  'milestones',
  'milestone_tasks',
  'issue_links',
];
const _moveKinds = {
  'metrics',
  'baseline',
  'rehearsal',
  'matrix',
  'api',
  'onboarding',
  'slo',
  'limit',
  'sources',
  'layout',
  'reader',
  'keyboard',
  'consumer',
  'sdk',
};
const _moveStatus = {
  'days': 'day,component,passed,total,last',
  'incidents': 'component,started,ended',
};
const _moveExcluded = [
  'Accounts and meetings',
  'Checkouts',
  'Computer bindings',
  'Queue',
  'Approvals',
  'Private views up to account allocation',
  'Other evidence',
];
const _moveColumns = {..._columns, ..._moveStatus};

/// Materialize from fixed columns under a single read transaction per file.
/// Do not export views, credential fields, live jobs, pairs or authorizations.
Map<String, List<RowData>> _portableData(File file, {bool status = false}) {
  _allowed(file.existsSync() && !FileSystemEntity.isLinkSync(file.path));
  final db = sql.sqlite3.open(file.path, mode: sql.OpenMode.readOnly);
  try {
    db.execute('PRAGMA trusted_schema=OFF; PRAGMA query_only=ON; BEGIN');
    final names = {
      for (final row in db.select(
        "SELECT name FROM sqlite_master WHERE type='table'",
      ))
        row['name'],
    };
    final result = <String, List<RowData>>{};
    for (final table in status ? _moveStatus.keys : _moveTables) {
      if (!names.contains(table)) continue;
      final cols = _moveColumns[table]!;
      result[table] = [
        for (final row in db.select('SELECT $cols FROM $table'))
          RowData.from(row),
      ];
    }
    if (!status) {
      _allowed(names.contains('tasks'));
      if (names.contains('operations')) {
        result['operations'] = [
          for (final row in db.select(
            'SELECT project,kind,id,body FROM operations',
          ))
            if (_moveKinds.contains(row['kind']))
              {...RowData.from(row), 'body': jsonDecode(row['body'])},
        ];
      }
    }
    return result;
  } finally {
    db.close();
  }
}

Map<String, int> _restorePortable(
  Map<String, List<RowData>> data,
  Directory destination,
  bool desktop,
) {
  final counts = <String, int>{};
  destination.createSync();
  _protect(destination.path, 0x1c0);
  void insert(sql.Database db, String table) {
    final list = data[table] ?? [],
        cols = _moveColumns[table]!,
        columns = cols.split(',');
    final values = [
      for (final row in list) [for (final key in columns) row[key]],
    ];
    for (final arguments in values) {
      db.execute(
        'INSERT INTO $table($cols) VALUES (${List.filled(columns.length, '?').join(',')})',
        arguments,
      );
    }
    final actual = db.select('SELECT $cols FROM $table');
    final expected = values.map(jsonEncode).sorted();
    final restored = actual
        .map((row) => jsonEncode([for (final key in columns) row[key]]))
        .sorted();
    _allowed(const ListEquality().equals(restored, expected));
    counts[table] = actual.length;
  }

  void create(String filename, void Function(sql.Database) body) {
    final file = File(p.join(destination.path, filename))
      ..createSync(exclusive: true);
    _protect(file.path, 0x180);
    final db = sql.sqlite3.open(file.path);
    try {
      db.execute(
        'PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; BEGIN IMMEDIATE',
      );
      body(db);
      _check(db);
      _allowed(
        db.select('PRAGMA integrity_check').single.values.single == 'ok',
      );
      db.execute('COMMIT');
    } finally {
      db.close();
    }
  }

  create('board.sqlite3', (db) {
    for (final ddl in _schema) {
      db.execute(ddl);
    }
    db.userVersion = 1;
    for (final table in _moveTables) {
      insert(db, table);
    }
    final operations = data['operations'] ?? [];
    for (final row in operations) {
      _allowed(_moveKinds.contains(row['kind']));
      db.execute('INSERT INTO operations VALUES(?,?,?,?)', [
        row['project'],
        row['kind'],
        row['id'],
        jsonEncode(row['body']),
      ]);
    }
    counts['operations'] = db
        .select('SELECT count(*) AS n FROM operations')
        .single['n'];
    _allowed(counts['operations'] == operations.length);
    for (final table in [
      'sessions',
      'accounts',
      'board_views',
      'order_decisions',
    ]) {
      _allowed(db.select('SELECT count(*) AS n FROM $table').single['n'] == 0);
    }
  });
  if (data.keys.any(_moveStatus.containsKey)) {
    create(desktop ? 'desktop-status.db' : 'web-status.db', (db) {
      db.execute(
        'CREATE TABLE days(day TEXT,component TEXT,passed INTEGER,total INTEGER,last INTEGER,PRIMARY KEY(day,component))',
      );
      db.execute(
        'CREATE TABLE incidents(component TEXT,started INTEGER,ended INTEGER,PRIMARY KEY(component,started))',
      );
      for (final key in _moveStatus.keys) {
        insert(db, key);
      }
    });
  }
  return counts;
}

void _checkPortableTables(Map<String, List<RowData>> data) {
  _allowed(
    data.keys.every(
      (key) =>
          _moveTables.contains(key) ||
          key == 'operations' ||
          _moveStatus.containsKey(key),
    ),
  );
  for (final row in data['operations'] ?? const <RowData>[]) {
    _allowed(_moveKinds.contains(row['kind']));
  }
}

void verifyPortableData(
  Directory folder,
  RowData plan,
  Map<String, List<RowData>> expected,
) {
  _checkPortableTables(expected);
  _allowed(plan['schema'] == 1 && plan['paused'] == true);
  final restored = <String, List<RowData>>{};
  for (final entry in plan['entries']) {
    final String name = entry['name'];
    final key = p.basenameWithoutExtension(name);
    _allowed(
      expected.containsKey(key) &&
          name == '$key.json' &&
          !restored.containsKey(key),
    );
    final file = File(p.join(folder.path, name));
    _allowed(
      !FileSystemEntity.isLinkSync(file.path) &&
          file.existsSync() &&
          file.lengthSync() == entry['size'],
    );
    final bytes = file.readAsBytesSync();
    _allowed(sha256.convert(bytes).toString() == entry['sha256']);
    final list = (jsonDecode(utf8.decode(bytes)) as List).cast<RowData>();
    _allowed(list.length == entry['count']);
    restored[key] = list;
  }
  _allowed(const DeepCollectionEquality().equals(restored, expected));
}

RowData _buildTransfer(
  Map<String, List<RowData>> data,
  Directory dir,
  bool desktop,
) {
  _checkPortableTables(data);
  final watch = Stopwatch()..start();
  final entries = <RowData>[];
  for (final entry in data.entries) {
    final file = File(p.join(dir.path, '${entry.key}.json'))
      ..createSync(exclusive: true);
    _protect(file.path, 0x180);
    file.writeAsStringSync(_reportLine(entry.value), flush: true);
    entries.add({
      'classification': _moveStatus.containsKey(entry.key)
          ? 'operational'
          : 'project-private',
      'name': p.basename(file.path),
      'size': file.lengthSync(),
      'sha256': sha256.convert(file.readAsBytesSync()).toString(),
      'count': entry.value.length,
    });
  }
  final plan = <String, dynamic>{
    'schema': 1,
    'entries': entries,
    'excluded': _moveExcluded,
    'paused': true,
    'rollback':
        'Discard the target and start the unchanged source profile again.',
  };
  verifyPortableData(dir, plan, data);
  final counts = _restorePortable(
    data,
    Directory(p.join(dir.path, 'profile')),
    desktop,
  );
  final delta = {
    for (final row in entries)
      p.basenameWithoutExtension(row['name']):
          row['count'] - (counts[p.basenameWithoutExtension(row['name'])] ?? 0),
  };
  _allowed(delta.values.every((v) => v == 0));
  plan.addAll({
    'imported': counts,
    'restoreMs': watch.elapsedMilliseconds,
    'countDifferences': delta,
  });
  final file = File(p.join(dir.path, 'manifest.json'))
    ..createSync(exclusive: true);
  _protect(file.path, 0x180);
  file.writeAsStringSync(_prettyJSON.convert(plan), flush: true);
  return plan;
}

Future<RowData> profileTransfer(
  File board,
  Directory destination, {
  File? status,
}) async {
  _allowed(
    FileSystemEntity.typeSync(destination.path, followLinks: false) ==
        FileSystemEntityType.notFound,
  );
  final data = _portableData(board);
  if (status != null) data.addAll(_portableData(status, status: true));
  final tmp = await destination.parent.createTemp('.factory-transfer-');
  try {
    final folder = Directory(p.join(tmp.path, 'transfer'));
    await _privateDirectory(folder);
    final result = _buildTransfer(
      data,
      folder,
      status != null && p.basename(status.path) == 'desktop-status.db',
    );
    _allowed(
      FileSystemEntity.typeSync(destination.path, followLinks: false) ==
          FileSystemEntityType.notFound,
    );
    _moveNew(folder, destination);
    return result;
  } finally {
    await tmp.delete(recursive: true);
  }
}

extension _TransferRehearsal on _OperationsPage {
  Future<List<RowData>> profileSample() async {
    if (!admin) return [_card('Profile sample only for admins', [])];
    if (op == 'probe') {
      final status = File(
        p.join(
          db.file.parent.path,
          app.desktopMode ? 'desktop-status.db' : 'web-status.db',
        ),
      );
      final temp = await Directory.systemTemp.createTemp('profile-probe-');
      try {
        final plan = await profileTransfer(
          db.file,
          Directory(p.join(temp.path, 'transfer')),
          status: status.existsSync() ? status : null,
        );
        await keepVersion('moveProbe', {...plan, 'time': now});
      } finally {
        await temp.delete(recursive: true);
      }
    }
    return [
      _card(
        'Overall profile · isolated sample',
        ['Goal remains offline. Reassignment', ..._moveExcluded],
        actions: [_choice('Create a sample', 'probe')],
      ),
      for (final plan in (await all('moveProbe')).take(3))
        _report('Verified copy', plan, [
          plan['rollback'],
          for (final entry in plan['entries'])
            "${entry['name']} · ${entry['count']} Entries · ${entry['size']} Byte",
        ]),
    ];
  }
}
