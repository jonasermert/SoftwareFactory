part of '../../lab.dart';

/// Metadata only. Explicitly open read-only, distrust the stored schema and
/// obtain a consistent view of version and objects in a single transaction.
_Map schemaSnapshot(String path) {
  final db = sqlite.sqlite3.open(path, mode: sqlite.OpenMode.readOnly);
  try {
    db.execute(
      'PRAGMA trusted_schema=OFF; PRAGMA query_only=ON; PRAGMA busy_timeout=5000; BEGIN',
    );
    return {
      'version': db.select('PRAGMA user_version').single.values.first,
      'objects': {
        for (final row in db.select(
          "SELECT type,name,sql FROM sqlite_master WHERE type IN ('table','index') AND sql IS NOT NULL AND substr(name,1,7) != 'sqlite_' ORDER BY type,name",
        ))
          "${row['type']}:${row['name']}": row['sql'],
      },
    };
  } finally {
    db.close();
  }
}

List _select(sqlite.Database db, String query) => [
  for (final row in db.select(query)) row.values.toList(),
];
int _version(sqlite.Database db) =>
    db.select('SELECT n FROM version').single['n'];
const _syncColumn = 'ALTER TABLE notes ADD COLUMN synced INTEGER DEFAULT 0';
const _titleIndex = 'CREATE INDEX notes_title ON notes(title)';
List _migrate(sqlite.Database db, int from, {bool stop = false}) {
  _check(from >= 1 && from <= 3 && _version(db) == from);
  for (var n = from; n < 3; n++) {
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(n == 1 ? _syncColumn : _titleIndex);
      db.execute('UPDATE version SET n=?', [n + 1]);
      if (stop) throw const _StopUpgrade();
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
  return _select(db, 'SELECT sql FROM sqlite_master ORDER BY name');
}

class _StopUpgrade implements Exception {
  const _StopUpgrade();
}

// Use independent starting databases. A v1 upgrade alone never exercises
// reopening a v2 database containing a mix of existing sync flags.
_Map _compareUpgrades(sqlite.Database original, int count) {
  const contents = 'SELECT id, title, synced FROM notes ORDER BY id';
  const legacy = 'SELECT id, title FROM notes ORDER BY id';
  final rows = _select(original, legacy);
  final target = sqlite.sqlite3.copyIntoMemory(original);
  try {
    target.execute(
      'BEGIN; $_syncColumn; $_titleIndex; UPDATE version SET n=3; COMMIT',
    );
    final schema = _migrate(target, 3);
    var same =
        rows.length == count &&
        _equal.equals(_select(target, contents), [
          for (final row in rows) [...row, 0],
        ]);
    for (final version in [1, 2]) {
      final source = sqlite.sqlite3.copyIntoMemory(original);
      try {
        if (version == 2) {
          source.execute(
            'BEGIN; $_syncColumn; UPDATE notes SET synced=1 WHERE id%2=1; '
            'UPDATE version SET n=2; COMMIT',
          );
        }
        final expected = [
          for (final row in rows)
            [...row, version == 2 ? (row.first as int) % 2 : 0],
        ];
        const objects = 'SELECT sql FROM sqlite_master ORDER BY name';
        final sourceSchema = _select(source, objects);
        final upgraded = sqlite.sqlite3.copyIntoMemory(source);
        try {
          final migrated = _migrate(upgraded, version);
          same =
              same &&
              _version(upgraded) == 3 &&
              _equal.equals(schema, migrated) &&
              _equal.equals(_select(upgraded, contents), expected) &&
              upgraded.select('PRAGMA integrity_check').single.values.single ==
                  'ok' &&
              _version(source) == version &&
              _equal.equals(_select(source, objects), sourceSchema) &&
              _equal.equals(
                _select(source, version == 1 ? legacy : contents),
                version == 1 ? rows : expected,
              );
        } finally {
          upgraded.close();
        }
      } finally {
        source.close();
      }
    }
    return {'same': same, 'rows': rows.length};
  } finally {
    target.close();
  }
}

dynamic _drill(int phase, int count) {
  _check(count >= 0 && count <= 500);
  final db = sqlite.sqlite3.openInMemory();
  try {
    db.execute(
      'CREATE TABLE version(n INTEGER); INSERT INTO version VALUES(1); CREATE TABLE notes(id INTEGER PRIMARY KEY,title TEXT); BEGIN',
    );
    for (var i = 0; i < count; i++) {
      db.execute('INSERT INTO notes(title) VALUES(?)', ['$i']);
    }
    db.execute('COMMIT');
    if (phase == 276) {
      try {
        _migrate(db, 1, stop: true);
        throw StateError('Expected interruption');
      } on _StopUpgrade {
        final version = _version(db);
        _migrate(db, version);
        return [
          version,
          db.select('SELECT COUNT(DISTINCT id) FROM notes').single.values.first,
          db.select('PRAGMA integrity_check').single.values.first,
        ];
      }
    }
    if (phase == 275) return _compareUpgrades(db, count);
    final copy = sqlite.sqlite3.copyIntoMemory(db);
    try {
      const query = 'SELECT id, title FROM notes ORDER BY id';
      final expected = _select(db, query);
      void verify() {
        _check(
          copy.select('PRAGMA integrity_check').single.values.single == 'ok' &&
              _version(copy) == 1,
        );
        _check(
          _equal.equals(
            copy
                .select('PRAGMA table_info(notes)')
                .map((r) => r['name'])
                .toList(),
            ['id', 'title'],
          ),
        );
        _check(_equal.equals(_select(copy, query), expected));
      }

      verify();
      _migrate(db, 1);
      verify();
      return [_version(db), _version(copy)];
    } finally {
      copy.close();
    }
  } finally {
    db.close();
  }
}

_Map _fixtures(dynamic seed, int parents, int children) {
  _check(parents >= 1 && parents <= 500 && children >= 1 && children <= 500);
  final ids = List.generate(parents, (i) => i);
  if (seed is! _Map) {
    final rng = _FixtureRandom(seed);
    return {
      'ids': ids,
      'rows': [
        for (var i = 0; i < children; i++) [i, rng.below(parents)],
      ],
    };
  }
  _check(seed['schema'] == 'notes-v1' && seed['value'] is int);
  final rng = _FixtureRandom(seed['value']);
  final db = sqlite.sqlite3.openInMemory();
  try {
    db.execute(
      'PRAGMA foreign_keys=ON; CREATE TABLE owners(id INTEGER PRIMARY KEY); CREATE TABLE notes(id INTEGER PRIMARY KEY,owner INTEGER REFERENCES owners(id),title TEXT CHECK(length(title)<=64));',
    );
    for (final id in ids) {
      db.execute('INSERT INTO owners VALUES(?)', [id]);
    }
    final titles = ['', 'x' * 64, null, 'Exercise'];
    final rows = [
      for (var i = 0; i < children; i++) [i, rng.below(parents), titles[i % 4]],
    ];
    for (final row in rows) {
      db.execute('INSERT INTO notes VALUES(?,?,?)', row);
    }
    return {
      'ids': ids,
      'rows': rows,
      'foreignKeyErrors': _select(db, 'PRAGMA foreign_key_check'),
    };
  } finally {
    db.close();
  }
}

dynamic _schemaProof(
  dynamic schema,
  String fixture,
  List platforms,
  List checks,
) {
  if (schema is! _Map)
    return [
      for (final p in platforms)
        if (!checks.any(
          (r) => r[0] == p && r[1] == schema && r[2] == fixture && r[3] == true,
        ))
          p,
    ];
  _check(
    RegExp('^[0-9a-f]{64}\$').hasMatch(fixture) &&
        platforms.isNotEmpty &&
        platforms.toSet().length == platforms.length,
  );
  final sha = _digestJson(schema, compact: true);
  final results = <String, dynamic>{};
  for (final platform in platforms) {
    final matches = checks
        .where(
          (r) =>
              r['platform'] == platform &&
              r['fixture'] == fixture &&
              r['schema'] == sha &&
              r['source'] == schema['version'],
        )
        .toList();
    if (matches.length != 1) {
      results[platform] = {'passed': false, 'reason': 'missing or ambiguous'};
      continue;
    }
    final row = matches.single;
    _check(
      row['ms'] is int &&
          row['ms'] >= 0 &&
          row.containsKey('data') &&
          row.containsKey('rollback'),
    );
    results[platform] = {
      'ms': row['ms'],
      'data': row['data'],
      'rollback': row['rollback'],
      'passed': row['data'] == true && row['rollback'] == true,
    };
  }
  return {
    'schema': sha,
    'fixture': fixture,
    'source': schema['version'],
    'platforms': results,
  };
}

dynamic _database(int phase, _Map a) {
  switch (phase) {
    case 271:
      return {
        for (final row in a['adapters'])
          row[0]: {
            'type': row[1],
            'persistent': row[1] != 'memory',
            'location': row[2],
          },
      };
    case 272:
      final x = a['before'], y = a['after'];
      if (x is _Map && y is _Map) {
        final _Map before = x['objects'], after = y['objects'];
        return {
          'before': _digestJson(x, compact: true),
          'after': _digestJson(y, compact: true),
          'versions': [x['version'], y['version']],
          'added': _diff(after.keys.toList(), before.keys.toList()),
          'removed': _diff(before.keys.toList(), after.keys.toList()),
          'changed': before.keys
              .where((k) => after.containsKey(k) && before[k] != after[k])
              .sorted(),
        };
      }
      return {'added': _diff(y, x), 'removed': _diff(x, y)};
    case 273:
      final List versions = a['versions'], steps = a['steps'];
      final gaps = [];
      for (var i = 1; i < versions.length; i++) {
        final pair = [versions[i - 1], versions[i]];
        final count = steps.where((row) => _equal.equals(pair, row)).length;
        if (count != 1) gaps.add([...pair, count]);
      }
      return gaps;
    case 274:
      return _fixtures(a['seed'], a['parents'], a['children']);
    case 275:
    case 276:
    case 278:
      return _drill(phase, a['count']);
    case 277:
      final _Map after = a['after'];
      return [
        for (final e in _entries(a['before']))
          if (!a['approved'].contains(e.key) &&
              (!after.containsKey(e.key) ||
                  e.value != null &&
                      (after[e.key] == null ||
                          after[e.key].toString().runes.length <
                              e.value.toString().runes.length)))
            e.key,
      ];
    case 279:
      final data = Map<String, dynamic>.from(a['defaults']);
      for (final e in _entries(a['old'])) {
        final key = a['renames'][e.key] ?? e.key;
        if (data.containsKey(key) &&
            e.value.runtimeType == data[key].runtimeType)
          data[key] = e.value;
      }
      return data;
    case 280:
      return _schemaProof(
        a['schema'],
        a['fixture'],
        a['platforms'],
        a['checks'],
      );
    default:
      throw const FormatException();
  }
}
