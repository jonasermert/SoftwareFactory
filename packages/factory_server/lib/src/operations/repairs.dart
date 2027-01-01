part of '../../factory_server.dart';

RowData _point(RowData finding, RowData data) {
  final index = data['point'], points = finding['locations'] as List;
  _ensure(index is int && index >= 0 && index < points.length);
  return points[index] as RowData;
}

File _source(String directory, String relative) {
  try {
    return diagnosticFile(Directory(directory), relative);
  } on FormatException {
    throw const CheckFailure('changed');
  }
}

List<String> _sourceLines(List<int> raw) {
  // Preserve a leading BOM and individual line endings byte-for-byte.
  String text;
  try {
    text = utf8.decode([32, ...raw]).substring(1);
  } on FormatException {
    throw const CheckFailure('unsupported');
  }
  final parts = <String>[];
  var offset = 0;
  for (final match in RegExp(
    r'\r\n|[\n\r\v\f\x1c-\x1e\x85\u2028\u2029]',
  ).allMatches(text)) {
    parts.add(text.substring(offset, match.end));
    offset = match.end;
  }
  if (offset < text.length) parts.add(text.substring(offset));
  _ensure(parts.length <= 4000, 'unsupported');
  return parts;
}

Future<List<String>?> _previous(
  Directory root,
  File file,
  RowData? base,
) async {
  final commit = base?['commit'];
  if (commit is! String || !RegExp(r'^[a-f0-9]{40,64}$').hasMatch(commit))
    return null;
  final path = p.relative(file.path, from: root.path).replaceAll('\\', '/');
  if (!p.isWithin(root.path, file.path)) return null;
  final object = '$commit:$path';
  Future<String> read(String action) =>
      _inspectGit(root, ['--no-replace-objects', 'cat-file', action, object]);
  try {
    if (int.parse(await read('-s')) > 262144) return null;
    final value = await read('blob');
    if (value.contains('\x00')) return null;
    final lines = const LineSplitter().convert(value);
    if (lines.length <= 4000) return lines;
  } on Exception {
    // An unavailable or unreadable baseline cannot supply replacement text.
  }
  return null;
}

String _hashBytes(List<int> input) => sha256.convert(input).toString();

typedef _Review = ({
  RowData info,
  File file,
  List<int> raw,
  List<String> lines,
});

extension _ReviewRepair on FlutterChecks {
  Future<_Review> _preview(RowData state, RowData data) async {
    final String key = state['key'], directory = state['directory'];
    final (row, issue) = finding(key, data, directory);
    final point = _point(issue, data);
    final file = _source(directory, point['file']);
    final raw = await _editable(file);
    final lines = _sourceLines(raw);
    final int i = point['line'] - 1;
    _ensure(
      i >= 0 && i < lines.length && lines[i].runes.length <= 1200,
      'changed',
    );
    final current = lines
        .map((s) => s.replaceFirst(RegExp(r'[\r\n]+$'), ''))
        .toList();
    final (records, output) = history(key, row['id']);
    final report = diagnoseCheck(
      records,
      row['id'],
      output,
      app.board.projects[key]!['name'],
    );
    _ensure(report != null, 'changed');
    final RowData? base = report!['baseline'];
    final old = await _previous(Directory(state['path']), file, base);
    final edits = <(String, String)>[];
    String? changes;
    if (old != null) {
      final result = reviewLines(old, current, base!['commit'], i);
      changes = result.changes;
      if (result.previous != null)
        edits.add(('Line from the previous commit', result.previous!));
    }
    if (row['mode'] == 'analyze') {
      final value = lintReplacement(
        issue['title'],
        current[i],
        point['column'] - 1,
      );
      if (value != null && !edits.any((entry) => entry.$2 == value))
        edits.insert(0, ('Correct Dart note', value));
    }
    final context = [
      for (var j = max(0, i - 4); j < min(i + 5, current.length); j++)
        '${(j + 1).toString().padLeft(4)}  ${current[j]}',
    ].join('\n');
    return (
      file: file,
      raw: raw,
      lines: lines,
      info: <String, dynamic>{
        'file': point['file'],
        'line': i + 1,
        'context': context,
        'changes': changes,
        'baseline': base,
        'mode': row['mode'],
        'proposals': [
          for (final (label, value) in edits)
            {
              'label': label,
              'before': current[i],
              'after': value,
              'token': _digest(
                _canonical([
                  key,
                  directory,
                  state['commit'],
                  state['branch'],
                  row['id'],
                  point,
                  _hashBytes(raw),
                  value,
                ]),
              ),
            },
        ],
      },
    );
  }

  T _repairs<T>(T Function(sql.Database) action) {
    final file = File(p.join(app.db.file.parent.path, 'repairs.sqlite3'));
    _ensure(!FileSystemEntity.isLinkSync(file.path), 'storage');
    final db = sql.sqlite3.open(file.path);
    try {
      _protect(file.path, 0x180);
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('PRAGMA busy_timeout=2000');
      db.execute(
        'CREATE TABLE IF NOT EXISTS repairs(id TEXT PRIMARY KEY,project TEXT,directory TEXT,branch TEXT,sha TEXT,file TEXT,line INTEGER,original TEXT,applied TEXT,mode TEXT)',
      );
      db.execute('BEGIN IMMEDIATE');
      final value = action(db);
      db.execute('COMMIT');
      return value;
    } finally {
      db.close();
    }
  }

  Future<RowData> _repairAction(
    String key,
    RowData data,
    Future<void> Function() authorize,
  ) async {
    _ensure(
      !busy && !closed && !app.dependencies.busy && !app.releases.busy,
      'busy',
    );
    _launching = true;
    try {
      final state = await app.inspectFlutter(key);
      final String directory = state['directory'],
          branch = state['branch'],
          sha = state['commit'];
      _ensure(directory == data['directory'], 'changed');
      Future<void> confirm() async {
        final next = await app.inspectFlutter(key);
        _ensure(
          next['directory'] == directory &&
              next['branch'] == branch &&
              next['commit'] == sha &&
              next['path'] == state['path'],
          'changed',
        );
        _ensure(!closed, 'busy');
        await authorize();
      }

      void forget(String id) => _repairs(
        (db) => db.execute('DELETE FROM repairs WHERE id=? AND project=?', [
          id,
          key,
        ]),
      );
      if (data['action'] == 'repairUndo') {
        final item = _repairs(
          (db) => db.select(
            'SELECT * FROM repairs WHERE project=? ORDER BY rowid DESC LIMIT 1',
            [key],
          ).firstOrNull,
        );
        _ensure(
          item != null &&
              data['token'] is String &&
              item['id'] == data['token'] &&
              item['directory'] == directory &&
              item['branch'] == branch &&
              item['sha'] == sha,
          'changed',
        );
        final file = _source(directory, item!['file']);
        final raw = await _editable(file);
        _ensure(_hashBytes(raw) == item['applied'], 'changed');
        final lines = _sourceLines(raw);
        final int index = item['line'] - 1;
        _ensure(
          index >= 0 &&
              index < lines.length &&
              item['original'] is String &&
              _sourceLines(utf8.encode(item['original'])).length == 1,
          'storage',
        );
        lines[index] = item['original'];
        await _replaceChecked(file, raw, utf8.encode(lines.join()), () async {
          await confirm();
          _ensure(_undo(key)?['id'] == item['id'], 'changed');
        });
        forget(item['id']);
        return {'undone': true};
      }
      final review = await _preview(state, data);
      final info = review.info;
      await confirm();
      if (data['action'] == 'repairPreview') return info;
      final proposal = (info['proposals'] as List).firstWhereOrNull(
        (v) => v['token'] == data['token'],
      );
      _ensure(data['action'] == 'repairApply' && proposal != null, 'changed');
      _ensure(
        _execute != _runFlutter ||
            _tool(Platform.isWindows ? 'flutter.bat' : 'flutter') != null,
        'sdk',
      );
      final int i = info['line'] - 1;
      final original = review.lines[i];
      review.lines[i] =
          proposal['after'] +
          original.substring((proposal['before'] as String).length);
      final after = utf8.encode(review.lines.join());
      _ensure(
        after.length <= 262144 && review.lines[i].runes.length <= 1202,
        'unsupported',
      );
      final id = _identifier();
      // Persist the recovery record before replacing the file. The digest
      // prevents undo from overwriting any subsequent independent edits.
      _repairs((db) {
        db.execute('INSERT INTO repairs VALUES(?,?,?,?,?,?,?,?,?,?)', [
          id,
          key,
          directory,
          branch,
          sha,
          info['file'],
          i + 1,
          original,
          _hashBytes(after),
          info['mode'],
        ]);
        db.execute(
          'DELETE FROM repairs WHERE project=? AND rowid NOT IN (SELECT rowid FROM repairs WHERE project=? ORDER BY rowid DESC LIMIT 20)',
          [key, key],
        );
      });
      try {
        await _replaceChecked(review.file, review.raw, after, () async {
          await confirm();
          _ensure(_undo(key)?['id'] == id, 'changed');
        });
      } catch (_) {
        forget(id);
        rethrow;
      }
      _launching = false;
      try {
        await start(
          key,
          info['mode'],
          directory,
          trigger: 'repair',
          expected: (branch, sha),
          authorize: authorize,
        );
        return {'applied': true, 'started': true};
      } on Exception {
        return {'applied': true, 'started': false};
      }
    } on sql.SqliteException {
      throw const CheckFailure('storage');
    } on FileSystemException {
      throw const CheckFailure('changed');
    } finally {
      _launching = false;
    }
  }
}
