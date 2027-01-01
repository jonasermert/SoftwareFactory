part of '../../factory_server.dart';

// Separate Drift connection and database file for disposable rehearsals.
final class _Rehearsal extends BoardStore {
  _Rehearsal(File file, sql.Database database) : super._(file, database);
}

const _columns = {
  'accounts': 'name,display,role,projects,enabled,salt,verifier',
  'board_views': 'id,owner,name,filters,revision,startup',
  'tasks': 'id,project,title,state,revision,details',
  'milestones': 'id,project,goal,start,end,revision,closed',
  'milestone_tasks': 'task,milestone',
  'work_orders': 'task,version,document',
  'order_decisions':
      'task,version,stage,sha,head,actor,verdict,reason,evidence,created',
  'issue_links': 'task,repository_id,number,repository,fetched',
  'task_events': 'id,task,kind,message,created',
  'audit': 'id,created,actor,action,target',
  'pilot_state': 'id,payload',
  'pilot_decisions': 'id,binding,verdict,actor,reason,stamp',
};
const _pilot = [
  'CREATE TABLE IF NOT EXISTS pilot_state(id INTEGER PRIMARY KEY,payload TEXT)',
  'CREATE TABLE IF NOT EXISTS pilot_decisions(id INTEGER PRIMARY KEY,binding TEXT,verdict TEXT,actor TEXT,reason TEXT,stamp INTEGER)',
];
final _backupName = RegExp(
  r'^(daily|manual|before-restore)-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}\.sqlite3$',
);

File _backupPath(Directory state, dynamic name) {
  _require(name is String && _backupName.hasMatch(name));
  final folder = Directory(p.join(state.path, 'backups'));
  _require(!FileSystemEntity.isLinkSync(folder.path));
  return File(p.join(folder.path, name));
}

// File.exists also returns false for a directory. Only an absent path
// can represent a legacy snapshot without a checksum.
bool _hasManifest(File manifest) {
  final type = FileSystemEntity.typeSync(manifest.path, followLinks: false);
  if (type == FileSystemEntityType.notFound) return false;
  _require(type == FileSystemEntityType.file);
  return true;
}

String? _sidecar(File file) {
  final manifest = File(p.setExtension(file.path, '.sha256'));
  if (!_hasManifest(manifest)) return null;
  _require(manifest.lengthSync() == 64);
  return manifest.readAsStringSync(encoding: ascii);
}

Set<String> _safeBoardTables(sql.Database source) {
  final schema = source.select('SELECT type,name,sql FROM sqlite_master');
  _require(
    schema.every(
      (r) =>
          r['type'] != 'trigger' &&
          r['type'] != 'view' &&
          !RegExp(
            r'^\s*CREATE\s+VIRTUAL\b',
            caseSensitive: false,
          ).hasMatch(r['sql'] as String? ?? ''),
    ),
  );
  _require(
    source
        .select('PRAGMA table_list')
        .every((r) => r['type'] != 'virtual' && r['type'] != 'shadow'),
  );
  return schema
      .where((r) => r['type'] == 'table')
      .map((r) => r['name'] as String)
      .toSet();
}

Set<String> _validateSource(sql.Database source, Set<String> workers) {
  _require(source.userVersion == 1);
  final names = _safeBoardTables(source);
  _require(names.containsAll(['accounts', 'tasks', 'task_events', 'audit']));
  _require(names.contains('milestones') == names.contains('milestone_tasks'));
  _require(!names.contains('order_decisions') || names.contains('work_orders'));
  for (final table in _columns.keys.where(names.contains)) {
    final columns = source.select('PRAGMA table_xinfo($table)');
    _require(
      columns.every((r) => r['hidden'] == 0) &&
          columns.map((r) => r['name']).join(',') == _columns[table],
    );
  }
  _check(source);
  var hasAdmin = false;
  for (final r in source.select('SELECT * FROM accounts')) {
    final keys = jsonDecode(r['projects'] as String);
    _require(
      _username.hasMatch(r['name'] as String) &&
          r['display'] is String &&
          ['admin', 'operator', 'developer', 'viewer'].contains(r['role']) &&
          [0, 1].contains(r['enabled']) &&
          keys is List &&
          keys.every((k) => k is String) &&
          r['salt'] is Uint8List &&
          (r['salt'] as Uint8List).length == 16 &&
          r['verifier'] is Uint8List &&
          (r['verifier'] as Uint8List).length == 64,
    );
    if (r['enabled'] == 1 && r['role'] == 'admin') hasAdmin = true;
  }
  _require(hasAdmin);
  final tasks = <int, RowData>{};
  for (final r in source.select('SELECT * FROM tasks')) {
    _require(
      ['todo', 'doing', 'done'].contains(r['state']) &&
          _positive(r['revision']) &&
          RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(r['project'] as String) &&
          (r['title'] as String).trim().isNotEmpty,
    );
    final fields = <String, dynamic>{
      ..._defaults,
      ...jsonDecode(r['details'] as String) as RowData,
    };
    _validate(fields, workers);
    tasks[r['id'] as int] = {
      ...fields,
      'project': r['project'],
      'state': r['state'],
    };
  }
  resolveDependencies(tasks);
  for (final r in source.select(
    "SELECT message FROM task_events WHERE kind='comment'",
  )) {
    _text(r['message'], 2000, true);
  }
  if (names.contains('board_views')) {
    for (final r in source.select('SELECT * FROM board_views')) {
      _require(
        _positive(r['id']) &&
            _positive(r['revision']) &&
            [0, 1].contains(r['startup']),
      );
      _validateView(r['name'], jsonDecode(r['filters'] as String));
    }
  }
  final versions = <int, List<RowData>>{};
  if (names.contains('work_orders')) {
    for (final r in source.select(
      'SELECT * FROM work_orders ORDER BY task,version',
    )) {
      final doc = verifyOrder(jsonDecode(r['document'] as String));
      final task = r['task'] as int;
      final history = versions.putIfAbsent(task, () => []);
      _require(
        doc['project'] == tasks[task]?['project'] &&
            task == doc['taskId'] &&
            doc['version'] == r['version'] &&
            doc['version'] == history.length + 1,
      );
      history.add(doc);
    }
  }
  if (names.contains('order_decisions')) {
    final approved = <String>{};
    for (final r in source.select(
      "SELECT * FROM order_decisions ORDER BY task,version,stage='review'",
    )) {
      final row = RowData.from(r);
      _validateDecision(row);
      final doc = versions[row['task']]![row['version'] - 1];
      _require(
        doc['sha256'] == row['sha'] &&
            doc['commit'] == row['head'] &&
            (row['actor'] as String).isNotEmpty &&
            row['created'] is String,
      );
      if (row['stage'] == 'review') {
        _require(approved.contains(row['sha']));
      } else if (row['verdict'] == 'approve') {
        approved.add(row['sha']);
      }
    }
  }
  if (names.contains('issue_links')) {
    for (final row in source.select('SELECT * FROM issue_links')) {
      _require(
        validGitHubId(row['repository_id']) &&
            validGitHubId(row['number']) &&
            validRepository(row['repository'] as String) &&
            DateTime.parse(row['fetched'] as String).isUtc,
      );
    }
  }
  if (names.contains('pilot_state')) {
    for (final row in source.select('SELECT payload FROM pilot_state')) {
      _require(jsonDecode(row['payload'] as String) is RowData);
    }
  }
  return names;
}

/// Copy explicitly enumerated columns as parameters. Never replay source SQL.
/// The caller has acquired the target write lock. Every error rolls back.
Future<void> _replace(
  BoardStore dest,
  sql.Database source,
  Set<String> names,
  TaskBoard board,
) async {
  _require(
    (await dest.rows(
      "SELECT 1 FROM operations WHERE kind='run' AND json_extract(body,'\$.state') IN ('running','cancelling','remote','leased','interrupted') LIMIT 1",
    )).isEmpty,
  );
  await dest.customStatement('DELETE FROM operations');
  for (final ddl in _pilot) await dest.customStatement(ddl);
  for (final table in [
    'sessions',
    'failures',
    ..._columns.keys.toList().reversed,
  ]) {
    await dest.customStatement('DELETE FROM $table');
  }
  for (final table in _columns.keys.where(names.contains)) {
    final cols = _columns[table]!;
    final marks = cols.split(',').map((_) => '?').join(',');
    final query =
        'SELECT $cols FROM $table ORDER BY 1,2${table == "order_decisions" ? ",3" : ""}';
    final rows = source.select(query);
    for (final row in rows) {
      await dest.customStatement(
        'INSERT INTO $table ($cols) VALUES ($marks)',
        row.values.toList(),
      );
    }
    final actual = await dest.rows(query);
    _require(actual.length == rows.length);
    for (var index = 0; index < actual.length; index++) {
      _require(
        const DeepCollectionEquality().equals(
          actual[index],
          RowData.from(rows[index]),
        ),
      );
    }
  }
  _require((await dest.rows('PRAGMA foreign_key_check')).isEmpty);
  _require(
    (await dest.rows('PRAGMA quick_check')).single.values.single == 'ok',
  );
  await _plans(dest, await board.graph());
}

extension Recovery on Dashboard {
  Future<RowData> _verified(
    File source, {
    String? digest,
    required String? actor,
  }) async {
    _require(
      FileSystemEntity.typeSync(source.path, followLinks: false) ==
              FileSystemEntityType.file &&
          !FileSystemEntity.identicalSync(source.path, db.file.path),
    );
    final folder = await db.file.parent.createTemp('.rehearsal-');
    try {
      // A raw copy of an active WAL database can silently omit committed data.
      // External imports use SQLite online backup. Named snapshots are sealed
      // artifacts and are checked byte-for-byte against their sidecars.
      final copy = File(p.join(folder.path, 'input.sqlite3'));
      if (_backupName.hasMatch(p.basename(source.path))) {
        _require(_snapshotIsSealed(source));
        await source.copy(copy.path);
        _require(_snapshotIsSealed(source));
      } else {
        final current = sql.sqlite3.open(
          source.path,
          mode: sql.OpenMode.readOnly,
        );
        try {
          current.execute('PRAGMA trusted_schema=OFF');
          final dest = sql.sqlite3.open(copy.path);
          try {
            await current.backup(dest).drain<void>();
          } finally {
            dest.close();
          }
        } finally {
          current.close();
        }
      }
      final hash = (await sha256.bind(copy.openRead()).first).toString();
      if (digest != null) _require(hash == digest);
      if (_backupName.hasMatch(p.basename(source.path)))
        _require((_sidecar(source) ?? hash) == hash);
      final input = sql.sqlite3.open(copy.path, mode: sql.OpenMode.readOnly);
      try {
        input.execute('PRAGMA trusted_schema=OFF');
        input.execute('BEGIN');
        final names = _validateSource(input, board.agents);
        if (actor != null) {
          _require(desktopMode);
          final safety = await snapshot(db.file, 'before-restore');
          await _replace(db, input, names, board);
          await db.audit(actor, 'desktop.restore', safety);
          return {'signedOut': true, 'safety': safety};
        }
        final trial = await BoardStore._open(folder, true);
        try {
          await trial.write(
            () => _replace(
              trial,
              input,
              names,
              TaskBoard(trial, board.projects, board.agents),
            ),
          );
          return {
            'file': p.basename(source.path),
            'sha256': hash,
            'tasks': (await trial.rows('SELECT count(*) FROM tasks'))
                .single
                .values
                .single,
            'comments': (await trial.rows(
              "SELECT count(*) FROM task_events WHERE kind='comment'",
            )).single.values.single,
            'pilot': names.intersection({
              'pilot_state',
              'pilot_decisions',
            }).toList()..sort(),
          };
        } finally {
          await trial.close();
        }
      } finally {
        input.close();
      }
    } finally {
      await folder.delete(recursive: true);
    }
  }

  Future<RowData> backupRequest(RowData data, RowData actor) async {
    if (actor['role'] != 'admin') throw const Denied();
    final action = data['action'];
    final result = <String, dynamic>{};
    if (action == 'probeBackup') {
      _require(
        _keys(data, {'action', 'file', 'sha256'}) && data['sha256'] is String,
      );
      result['report'] = await _verified(
        _backupPath(db.file.parent, data['file']),
        digest: data['sha256'],
        actor: null,
      );
    } else {
      _require(
        _keys(data, {'action'}) && ['backups', 'createBackup'].contains(action),
      );
      if (action == 'createBackup') {
        result['created'] = await snapshot(db.file, 'manual');
        await db.audit(actor['name'], 'board.backup', result['created']);
      }
    }
    return {...result, 'backups': await listBackups(db.file.parent)};
  }

  Future<RowData> desktopStorage(RowData data, RowData actor) async {
    if (!desktopMode || actor['role'] != 'admin') throw const Denied();
    final action = data['action'], state = db.file.parent;
    if (action == 'restore' || action == 'import') {
      _require(data['confirm'] == true && data['file'] is String);
      final path = data['file'] as String;
      if (action == 'import')
        _require(
          p.isAbsolute(path) &&
              [
                '.sqlite3',
                '.sqlite',
                '.db',
              ].contains(p.extension(path).toLowerCase()),
        );
      return _verified(
        action == 'restore' ? _backupPath(state, path) : File(path),
        actor: actor['name'],
      );
    }
    if (action == 'backup') {
      await db.audit(
        actor['name'],
        'desktop.backup',
        await snapshot(db.file, 'manual'),
      );
    } else {
      _require(action == 'status');
    }
    return {
      'folder': state.path,
      'schema': (await db.rows('PRAGMA user_version')).single.values.single,
      'size': db.file.lengthSync(),
      'sqlite': (await db.rows('SELECT sqlite_version()')).single.values.single,
      'tasks': (await db.rows('SELECT count(*) FROM tasks'))
          .single
          .values
          .single,
      'integrity':
          (await db.rows('PRAGMA quick_check')).single.values.single == 'ok',
      'warning': backupWarning,
      'backups': [
        for (final path in _backupFiles(state))
          {'file': p.basename(path.path), 'size': path.lengthSync()},
      ],
    };
  }
}

/// Offline recovery requires the independently retained digest even for old
/// backups without a sidecar. A rehearsal must not create or upgrade a live DB.
Future<RowData> restoreOfflineBoard(
  Directory root,
  Directory profile,
  String name,
  String digest, {
  bool confirm = false,
}) async {
  _require(
    RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) &&
        !FileSystemEntity.isLinkSync(profile.path),
  );
  final state = Directory(profile.resolveSymbolicLinksSync());
  final live = File(p.join(state.path, 'board.sqlite3'));
  final archive = _backupPath(state, name);
  _require(
    _regularLocalFile(live) &&
        _regularLocalFile(archive) &&
        !FileSystemEntity.identicalSync(live.path, archive.path),
  );
  void validateTarget() {
    _require(_regularLocalFile(live));
    final db = sql.sqlite3.open(live.path, mode: sql.OpenMode.readOnly);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      _require(
        db.userVersion == 1 &&
            _safeBoardTables(db)
                .containsAll(['tasks', 'task_events', 'accounts', 'audit']),
      );
      _check(db);
    } finally {
      db.close();
    }
  }

  validateTarget();
  final temp = await Directory.systemTemp.createTemp('factory-restore-');
  late final RowData preview;
  try {
    final trial = await Dashboard.open(
      root,
      Directory(temp.resolveSymbolicLinksSync()),
      desktopMode: true,
    );
    try {
      preview = await trial._verified(archive, digest: digest, actor: null);
    } finally {
      await trial.close();
    }
  } finally {
    await temp.delete(recursive: true);
  }
  if (!confirm) return preview;
  validateTarget();
  final app = await Dashboard.open(root, state, desktopMode: true);
  try {
    final result = await app.db.write(
      () => app._verified(
        _backupPath(state, name),
        digest: digest,
        actor: 'offline-admin',
      ),
    );
    return {...preview, ...result};
  } finally {
    await app.close();
  }
}
