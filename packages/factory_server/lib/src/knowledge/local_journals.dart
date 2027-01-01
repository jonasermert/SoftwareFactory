part of '../../factory_server.dart';

/// Dedicated local databases. These tables preserve the independent schemas
/// used by the legacy test history and synchronization rehearsal tools.
T _journal<T>(
  File file,
  T Function(sql.Database db) operation, {
  bool readOnly = false,
}) {
  // Windows can expose an 8.3 alias for TEMP. macOS can expose /var
  // through /private/var. Expand the trusted OS prefix only. Never resolve
  // a caller-controlled child before checking its path for links.
  final temp = Directory.systemTemp.absolute;
  final input = file.absolute;
  if (p.isWithin(temp.path, input.path) &&
      !p.split(input.path).contains('..')) {
    file = File(
      p.join(
        temp.resolveSymbolicLinksSync(),
        p.relative(input.path, from: temp.path),
      ),
    );
  }
  _allowed(_unlinked(file.parent), 'journal directory');
  final kind = _featureType(file.path);
  _allowed(
    kind == FileSystemEntityType.notFound ||
        (kind == FileSystemEntityType.file && _unlinked(file)),
    'journal file',
  );
  for (final suffix in ['-shm', '-wal', '-journal']) {
    _allowed(
      !FileSystemEntity.isLinkSync(file.path + suffix),
      'journal sidecar',
    );
  }
  final db = sql.sqlite3.open(
    file.path,
    mode: readOnly ? sql.OpenMode.readOnly : sql.OpenMode.readWriteCreate,
  );
  try {
    db.execute('PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=5000');
    if (readOnly) return operation(db);
    db.execute('BEGIN IMMEDIATE');
    try {
      final result = operation(db);
      db.execute('COMMIT');
      return result;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  } finally {
    db.close();
  }
}

bool _journalId(Object? value) => value is String && value.trim().isNotEmpty;

class TestRunHistory {
  TestRunHistory(this.file);
  final File file;

  void append(RowData row) {
    const keys = ['project', 'commit', 'sdk', 'platform', 'fixture', 'run'];
    _allowed(keys.every((key) => _journalId(row[key])), 'identity');
    _sha(row['commit']);
    final RowData tests = row['tests'], coverage = row['coverage'];
    _allowed(
      tests.isNotEmpty &&
          tests.values.every(
            ['passed', 'failed', 'skipped', 'infrastructure'].contains,
          ),
      'test statuses',
    );
    _allowed(coverage.keys.every(tests.containsKey), 'coverage');
    for (final value in coverage.values) {
      _allowed(
        value is List &&
            value.every((path) => path is String && path.isNotEmpty),
        'paths',
      );
    }
    _allowed(row['full'] is bool, 'full');
    final raw = lab.canonicalEvidenceJson({
      for (final k in [...keys, 'full', 'tests', 'coverage']) k: row[k],
    });
    final env = lab.canonicalEvidenceJson([
      row['sdk'],
      row['platform'],
      row['fixture'],
    ]);
    _journal(file, (db) {
      db.execute('''CREATE TABLE IF NOT EXISTS samples(
        id INTEGER PRIMARY KEY,project TEXT,revision TEXT,environment TEXT,run TEXT,body TEXT,
        UNIQUE(project,run))''');
      final old = db.select(
        'SELECT body FROM samples WHERE project=? AND run=?',
        [row['project'], row['run']],
      );
      if (old.isNotEmpty) {
        _allowed(old.single['body'] == raw, 'conflicting run');
        return;
      }
      db.execute(
        'INSERT INTO samples(project,revision,environment,run,body) VALUES(?,?,?,?,?)',
        [row['project'], row['commit'], env, row['run'], raw],
      );
    });
  }

  RowData query(String project, String commit, {int minimum = 3}) {
    _allowed(minimum >= 2, 'minimum');
    return _journal(file, (db) {
      final groups = <String, RowData>{};
      for (final record in db.select(
        'SELECT environment,body FROM samples WHERE project=? AND revision=? ORDER BY id',
        [project, commit],
      )) {
        final RowData row = decodeUniqueJson(record['body']);
        final group = groups.putIfAbsent(
          record['environment'],
          () => {'streak': <String, int>{}, 'coverage': <String, dynamic>{}},
        );
        final Map<String, int> streak = group['streak'];
        final RowData tests = row['tests'];
        for (final name in {...streak.keys, ...tests.keys}) {
          final paths = row['coverage'][name];
          final ok =
              row['full'] == true &&
              tests[name] == 'passed' &&
              paths is List &&
              paths.isNotEmpty;
          streak[name] = ok ? (streak[name] ?? 0) + 1 : 0;
        }
        if (row['full'] == true) group['coverage'] = row['coverage'];
      }
      for (final group in groups.values) {
        final Map<String, int> streak = group['streak'];
        group['confirmed'] = streak.keys
            .where((k) => streak[k]! >= minimum)
            .sorted();
      }
      return groups;
    }, readOnly: true);
  }
}

Object offlineJournal(File file, RowData event) {
  final account = event['account'];
  _allowed(_journalId(account), 'account');
  String encode(Object? data) => lab.canonicalEvidenceJson(data, compact: true);
  return _journal<Object>(file, (db) {
    db.execute('''CREATE TABLE IF NOT EXISTS factory_events(
        account TEXT NOT NULL, operation TEXT NOT NULL, payload TEXT NOT NULL,
        status TEXT NOT NULL, result TEXT, decision TEXT, receipt TEXT,
        PRIMARY KEY(account,operation))''');
    _allowed(
      db.select(
        "SELECT 1 FROM factory_events WHERE account<>? AND status<>'done' LIMIT 1",
        [account],
      ).isEmpty,
      'unconfirmed changes in another account',
    );
    final action = event['action'];
    if (action == 'list') {
      return [
        for (final r in db.select(
          'SELECT operation,status FROM factory_events WHERE account=? ORDER BY rowid',
          [account],
        ))
          {'operation': r['operation'], 'status': r['status']},
      ];
    }
    final key = event['operation'];
    _allowed(_journalId(key), 'operation');
    final args = [account, key];
    final row = db
        .select(
          'SELECT payload,status,result,decision,receipt FROM factory_events WHERE account=? AND operation=?',
          args,
        )
        .singleOrNull;
    if (action == 'queue') {
      final RowData versions = event['versions'];
      final raw = encode(versions);
      if (row != null) {
        _allowed(
          raw == row['payload'],
          'operation reused with different content',
        );
      } else {
        final result = lab.mergeOfflineFields(
          versions['base'],
          versions['local'],
          versions['remote'],
        );
        final status = result['blocked'].isEmpty ? 'pending' : 'conflict';
        db.execute('INSERT INTO factory_events VALUES(?,?,?,?,?,NULL,NULL)', [
          ...args,
          raw,
          status,
          encode(result),
        ]);
      }
    } else if (row == null) {
      throw const Denied(400, 'unknown operation');
    } else if (action == 'resolve') {
      final RowData choice = event['choose'];
      if (row['status'] != 'conflict') {
        _allowed(encode(choice) == row['decision'], 'already resolved');
      } else {
        final RowData result = decodeUniqueJson(row['result']),
            versions = decodeUniqueJson(row['payload']);
        final List blocked = result['blocked'];
        _allowed(
          choice.length == blocked.length && blocked.every(choice.containsKey),
          'resolve every conflicting field',
        );
        for (final e in choice.entries) {
          _allowed(['local', 'remote'].contains(e.value), 'side');
          final RowData selected = versions[e.value];
          if (selected.containsKey(e.key))
            result['merged'][e.key] = selected[e.key];
        }
        result['blocked'] = [];
        db.execute(
          "UPDATE factory_events SET status='pending',result=?,decision=? WHERE account=? AND operation=?",
          [encode(result), encode(choice), ...args],
        );
      }
    } else if (action == 'ack') {
      final receipt = event['receipt'];
      _allowed(
        _journalId(receipt) && row['status'] != 'conflict',
        'cannot confirm',
      );
      _allowed(
        row['receipt'] == null || row['receipt'] == receipt,
        'different receipt',
      );
      db.execute(
        "UPDATE factory_events SET status='done',receipt=? WHERE account=? AND operation=?",
        [receipt, ...args],
      );
    } else {
      _allowed(action == 'read', 'unsupported operation');
    }
    final saved = db
        .select(
          'SELECT status,result,decision FROM factory_events WHERE account=? AND operation=?',
          args,
        )
        .single;
    return {
      'operation': key,
      'status': saved['status'],
      'decision': saved['decision'] == null
          ? null
          : decodeUniqueJson(saved['decision']),
      ...decodeUniqueJson(saved['result']) as RowData,
    };
  });
}
