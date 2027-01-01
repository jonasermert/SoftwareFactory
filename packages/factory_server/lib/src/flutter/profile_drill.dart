part of '../../factory_server.dart';

typedef _BoardInventory = ({int version, Map<String, Set<String>> rows});

_BoardInventory _inventoryForDrill(File file) => _journal(file, (db) {
  // Read all tables from one snapshot even when the comparison board is live.
  db.execute('BEGIN');
  try {
    final version = db.userVersion;
    _allowed(version == 0 || version == 1, 'Unsupported board version');
    final names = _safeBoardTables(db);
    _allowed(names.contains('tasks'), 'board missing');
    _check(db);
    final columns = {
      'tasks': version == 0
          ? 'id,project,title,state,1'
          : 'id,project,title,state,revision',
      'task_events': 'id,task,kind,message,created',
      'work_orders': 'task,version,document',
      'order_decisions': 'task,version,stage,sha,head,actor,verdict',
    };
    final rows = <String, Set<String>>{};
    for (final e in columns.entries) {
      rows[e.key] = {
        if (names.contains(e.key))
          for (final row in db.select('SELECT ${e.value} FROM ${e.key}'))
            _digest(lab.canonicalEvidenceJson(row.values.toList())),
      };
    }
    return (version: version, rows: rows);
  } finally {
    db.execute('ROLLBACK');
  }
}, readOnly: true);

/// Migrate only a hash-verified independent copy. An unsealed WAL would
/// contain bytes outside the supplied digest, so reject it before opening.
Future<RowData> profileDrill(File source, String expected, {File? live}) async {
  Future<void> verify(File file) async {
    _allowed(_featureType(file.path) == FileSystemEntityType.file, 'backup');
    _allowed(_snapshotIsSealed(file), 'Unsealed backup');
    _allowed(
      (await sha256.bind(file.openRead()).first).toString() == expected,
      'digest',
    );
  }

  _allowed(RegExp(r'^[a-f0-9]{64}$').hasMatch(expected), 'digest');
  await verify(source);
  final elapsed = Stopwatch()..start();
  final temp = await Directory.systemTemp.createTemp('factory-board-drill-');
  try {
    final state = Directory(temp.resolveSymbolicLinksSync());
    _protect(state.path, 0x1c0);
    final copy = await source.copy(p.join(state.path, 'board.sqlite3'));
    _protect(copy.path, 0x180);
    await verify(copy);
    await verify(source);
    final before = _inventoryForDrill(copy);
    final board = await BoardStore._open(state, true);
    await board.close();
    final after = _inventoryForDrill(copy);
    elapsed.stop();
    final current = live == null ? null : _inventoryForDrill(live);
    return {
      'previous': before.version,
      'current': after.version,
      'reopenMs': elapsed.elapsedMilliseconds,
      'unchanged': before.rows.entries.every(
        (e) => after.rows[e.key]!.containsAll(e.value),
      ),
      'counts': {for (final e in after.rows.entries) e.key: e.value.length},
      'missingFromBackup': current == null
          ? null
          : {
              for (final e in current.rows.entries)
                e.key: e.value.difference(after.rows[e.key]!).length,
            },
    };
  } finally {
    await temp.delete(recursive: true);
  }
}
