part of '../../factory_server.dart';

class CheckFailure implements Exception {
  const CheckFailure(this.code);
  final String code;
}

void _ensure(bool condition, [String code = 'invalid']) {
  if (!condition) throw CheckFailure(code);
}

String _identifier() =>
    _random(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

extension LocalWorkspace on Dashboard {
  Map<String, String> links() {
    if (desktopMode) return storedLinks();
    final folders = managedCheckouts ? webCheckouts : storedLinks();
    return {
      for (final entry in folders.entries)
        if (board.projects.containsKey(entry.key)) entry.key: entry.value,
    };
  }

  /// Web and desktop keep separate lists, so the web server never inherits
  /// folders that were only shared with the desktop app.
  String get linkFile => desktopMode ? 'checkouts.json' : 'web-checkouts.json';

  /// Every stored folder, including those of projects that return to the
  /// catalog only after their owner signs in again.
  Map<String, String> storedLinks() {
    final path = File(p.join(db.file.parent.path, linkFile));
    if (!path.existsSync()) return {};
    _ensure(!FileSystemEntity.isLinkSync(path.path), 'storage');
    final data = jsonDecode(path.readAsStringSync());
    _ensure(
      data is RowData &&
          data.values.every((v) => v is String && p.isAbsolute(v)),
      'storage',
    );
    return Map<String, String>.from(data);
  }

  Future<RowData> inspectFlutter(String key) =>
      _inspectFlutter(key, allowInitial: false);

  Future<RowData> _inspectFlutter(
    String key, {
    required bool allowInitial,
  }) async {
    final path = links()[key], profile = board.projects[key];
    _ensure(path != null && profile != null, 'missing');
    _ensure(profile!['type'].startsWith('flutter-'), 'origin');
    final root = Directory(path!);
    final revision = await _verifiedRevision(
      key,
      allowInitial: allowInitial,
      reportOrigin: true,
    );
    _ensure(revision != null && links()[key] == path, 'changed');
    final directory = packageRoot(root, profile);
    final row = await LocalWorkspace._flutterStatus(key, root, directory);
    _ensure(
      links()[key] == path &&
          revision == row['commit'] &&
          await _verifiedRevision(
                key,
                allowInitial: allowInitial,
                reportOrigin: true,
              ) ==
              revision,
      'changed',
    );
    return row;
  }

  static Future<RowData> _flutterStatus(
    String key,
    Directory root,
    Directory directory,
  ) async {
    final path = root.path;
    // Git status may invoke locally configured programs. Disable all registered
    // external clean/process filters, filesystem monitors and submodule scans.
    final config = await _inspectGit(root, [
      'config',
      '--name-only',
      '--get-regexp',
      r'^filter\..*\.(process|clean)$',
    ], optional: true);
    final overrides = <String>[];
    for (final field in const LineSplitter().convert(config)) {
      _ensure(
        RegExp(r'^filter\.[a-zA-Z0-9_.-]+\.(clean|process)$').hasMatch(field),
        'filter',
      );
      overrides.addAll([
        '-c',
        '$field=',
        '-c',
        '${field.substring(0, field.lastIndexOf("."))}.required=false',
      ]);
    }
    final raw = await _inspectGit(root, [
      ...overrides,
      'status',
      '--porcelain=v2',
      '--branch',
      '-z',
      '--no-renames',
      '--ignore-submodules=all',
      '--untracked-files=normal',
    ]);
    final fields = raw.split('\x00');
    final head = fields
        .firstWhere((s) => s.startsWith('# branch.oid '))
        .substring(13);
    var branch = fields
        .firstWhere((s) => s.startsWith('# branch.head '))
        .substring(14);
    if (branch == '(detached)') branch = 'HEAD · ${head.substring(0, 8)}';
    return {
      'key': key,
      'path': path,
      'directory': directory.path,
      'branch': branch,
      'commit': head,
      'changes': fields
          .where((s) => s.isNotEmpty && !s.startsWith('# '))
          .length,
    };
  }
}

String? _tool(String name) {
  final paths = (Platform.environment['PATH'] ?? '').split(
    Platform.isWindows ? ';' : ':',
  );
  for (final dir in paths) {
    if (!p.isAbsolute(dir)) continue;
    final file = File(p.join(dir, name));
    if (file.existsSync() &&
        (Platform.isWindows || file.statSync().mode & 0x49 != 0))
      return file.resolveSymbolicLinksSync();
  }
  return null;
}

const _modes = {
  'analyze': ['analyze', '--no-pub'],
  'test': ['test', '--no-pub', '--reporter', 'expanded'],
  'coverage': ['test', '--no-pub', '--coverage', '--reporter', 'expanded'],
  'outdated': ['pub', 'outdated', '--json'],
};
typedef FlutterExecutor = Future<int> Function(
  Directory directory,
  List<String> args,
  Cancellation stop,
  LogOutput log,
);

Future<int> _runFlutter(
  Directory directory,
  List<String> args,
  Cancellation stop,
  LogOutput log,
) {
  final tool =
      _tool(Platform.isWindows ? 'flutter.bat' : 'flutter') ??
      (throw const CheckFailure('sdk'));
  final bin = p.dirname(tool);
  final env = checkEnvironment(Platform.environment)
    ..['FLUTTER_ROOT'] = p.dirname(bin);
  if (Platform.isWindows) {
    final String request;
    if (const ListEquality().equals(args, _listDevices)) {
      request = jsonEncode({'directory': directory.path, 'mode': 'devices'});
    } else if (args.length == 4 && args.first == 'test' && args[2] == '-d') {
      _ensure(
        const ListEquality().equals(args, _integrationArgs(args[1], args[3])),
      );
      request = jsonEncode({
        'directory': directory.path,
        'mode': 'integration',
        'test': args[1],
        'device': args[3],
      });
    } else if (const ListEquality().equals(args, _syncLock)) {
      request = jsonEncode({'directory': directory.path, 'mode': 'syncLock'});
    } else if (const ListEquality().equals(args, _install)) {
      request = jsonEncode({'directory': directory.path, 'mode': 'install'});
    } else if (const ListEquality().equals(args, _installLocked)) {
      request = jsonEncode({
        'directory': directory.path,
        'mode': 'installLocked',
      });
    } else if (args.length >= 4 && args[1] == 'upgrade') {
      final offline = args.length == 5;
      _ensure(const ListEquality().equals(args, _upgrade(args.last, offline)));
      request = jsonEncode({
        'directory': directory.path,
        'mode': 'upgrade',
        'package': args.last,
        'offline': offline,
      });
    } else {
      final mode = {..._modes, ..._releaseTools}.keys.firstWhere((mode) {
        final fixed = (_modes[mode] ?? _releaseTools[mode])!;
        return args.length >= fixed.length &&
            const ListEquality<String>().equals(
              args.take(fixed.length).toList(),
              fixed,
            );
      });
      final extra = args
          .skip((_modes[mode] ?? _releaseTools[mode])!.length)
          .toList();
      request = jsonEncode({
        'directory': directory.path,
        'mode': mode,
        if (extra.isNotEmpty) 'target': _targetFromArgs(extra),
      });
    }
    final command = Command('.', [
      Platform.resolvedExecutable,
      if (Platform.script.path.endsWith('.dart')) Platform.script.toFilePath(),
      '--flutter-worker',
    ]);
    return LocalProcesses(
      log,
      environment: env,
      inherit: false,
      attach: (child) => _attachJob(child, request),
    ).run(
      command,
      File(Platform.resolvedExecutable).parent,
      const Duration(minutes: 30),
      stop,
    );
  }
  final command = Command('.', [tool, '--suppress-analytics', ...args]);
  return LocalProcesses(
    log,
    environment: env,
    inherit: false,
  ).run(command, directory, const Duration(minutes: 30), stop);
}

Map<String, String> checkEnvironment(Map<String, String> source) =>
    checkoutEnvironment(source);

RowData _targetFromArgs(List<String> args) {
  _ensure(
    args.length == 2 &&
        args.first.startsWith('--name=^') &&
        args.first.endsWith(r'$'),
  );
  final pattern = args.first.substring(8, args.first.length - 1);
  final name = pattern.replaceAllMapped(RegExp(r'\\(.)'), (m) => m[1]!);
  _ensure(RegExp.escape(name) == pattern);
  return {'file': args.last, 'name': name};
}

class FlutterChecks {
  FlutterChecks(this.app, {FlutterExecutor? execute, EditorLauncher? editor})
    : _execute = execute ?? _runFlutter,
      _editor = editor ?? _launchEditor;
  final EditorLauncher _editor;
  final Dashboard app;
  final FlutterExecutor _execute;
  RowData? _active, _unsaved;
  bool _launching = false, closed = false;
  Cancellation? _stop;
  Future<RowData>? running;
  String? get activeKey => _active?['key'];
  String? get activeMode => _active?['mode'];
  bool get busy => _launching || _active != null;
  bool get enabled =>
      app.desktopMode || Platform.environment['FACTORY_WEB_TOOLS'] == '1';
  String get filename =>
      p.join(app.db.file.parent.path, 'flutter-checks.sqlite3');

  T _withDb<T>(T Function(sql.Database db) action) {
    _ensure(!FileSystemEntity.isLinkSync(filename), 'storage');
    final db = sql.sqlite3.open(filename);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('PRAGMA busy_timeout=1000');
      db.execute(
        'CREATE TABLE IF NOT EXISTS checks(id TEXT PRIMARY KEY,project TEXT NOT NULL,summary TEXT NOT NULL,output TEXT NOT NULL)',
      );
      return action(db);
    } finally {
      db.close();
    }
  }

  void _save(RowData row) => _withDb((db) {
    db.execute('BEGIN IMMEDIATE');
    db.execute('INSERT INTO checks VALUES (?,?,?,?)', [
      row['id'],
      row['key'],
      jsonEncode({...row}..remove('output')),
      row['output'],
    ]);
    db.execute(
      'DELETE FROM checks WHERE project=? AND rowid NOT IN (SELECT rowid FROM checks WHERE project=? ORDER BY rowid DESC LIMIT 50)',
      [row['key'], row['key']],
    );
    db.execute('COMMIT');
  });

  List<RowData> summaries(Set<String> keys) {
    if (keys.isEmpty || !File(filename).existsSync()) return [];
    return _withDb(
      (db) => [
        for (final r in db.select(
          'SELECT project,summary FROM checks ORDER BY rowid DESC',
        ))
          if (keys.contains(r['project']))
            jsonDecode(r['summary'] as String) as RowData,
      ],
    ).where((r) => r['target'] == null && keys.contains(r['key'])).toList();
  }

  (List<RowData>, String?) history(String key, String? selected) =>
      _withDb((db) {
        final rows = [
          for (final entry in db.select(
            'SELECT summary FROM checks WHERE project=? ORDER BY rowid DESC LIMIT 50',
            [key],
          ))
            jsonDecode(entry['summary'] as String) as RowData,
        ];
        final id = selected ?? rows.firstOrNull?['id'];
        final output = id == null
            ? null
            : db.select('SELECT output FROM checks WHERE project=? AND id=?', [
                    key,
                    id,
                  ]).firstOrNull?['output']
                  as String?;
        return (rows, output == null ? null : redactConsole(output));
      });

  (RowData, RowData) finding(String key, RowData data, String directory) {
    final id = data['selected'], index = data['index'];
    _ensure(id is String && id.isNotEmpty && index is int && index >= 0);
    final (rows, output) = history(key, id);
    final diagnosis = diagnoseCheck(
      rows,
      id,
      output,
      app.board.projects[key]!['name'],
    );
    _ensure(diagnosis != null && index < diagnosis['findings'].length);
    final row = rows.firstWhere((r) => r['id'] == id);
    _ensure(
      row['directory'] == directory && data['directory'] == directory,
      'changed',
    );
    return (row, diagnosis!['findings'][index] as RowData);
  }

  Future<String> start(
    String key,
    String mode,
    String directory, {
    String trigger = 'manual',
    (String, String)? expected,
    RowData? bench,
    RowData? retry,
    Future<void> Function()? authorize,
  }) async {
    _ensure(enabled && _modes.containsKey(mode));
    _ensure(
      !closed && !busy && !app.dependencies.busy && !app.releases.busy,
      'busy',
    );
    _launching = true;
    try {
      final row = await app._inspectFlutter(
        key,
        allowInitial:
            trigger == 'manual' &&
            expected == null &&
            bench == null &&
            retry == null,
      );
      _ensure(
        row['directory'] == directory &&
            (expected == null || expected == (row['branch'], row['commit'])),
        'changed',
      );
      final args = [..._modes[mode]!];
      final record = <String, dynamic>{
        ...row,
        'id': _identifier(),
        'mode': mode,
        'status': 'running',
        'output': '',
        'truncated': false,
        'started':
            '${DateTime.now().toUtc().toIso8601String().substring(0, 19)}+00:00',
        'seconds': 0,
        'trigger': trigger,
      };
      if (bench != null) {
        final count = bench['count'];
        _ensure(
          ['analyze', 'test'].contains(mode) &&
              count is int &&
              [3, 5, 10].contains(count),
        );
        _ensure(row['changes'] == 0 && row['commit'] != '(initial)', 'dirty');
        record.addAll({
          'series': _identifier(),
          'attempt': 1,
          'count': count,
          'trigger': 'bench',
          if (trigger == 'scheduledBench') 'scheduled': true,
        });
        if (bench.containsKey('previous')) {
          final rows = history(key, null).$1;
          final last = rows.firstWhereOrNull(
            (r) => r['id'] == bench['previous'],
          );
          _ensure(
            last != null &&
                last['trigger'] == 'bench' &&
                last['mode'] == mode &&
                last['count'] == count &&
                last['attempt'] < count &&
                ['passed', 'failed'].contains(last['status']) &&
                !rows.any(
                  (r) =>
                      r['series'] == last['series'] &&
                      r['attempt'] > last['attempt'],
                ),
          );
          _ensure(
            ['commit', 'branch', 'directory'].every((k) => last![k] == row[k]),
            'changed',
          );
          record.addAll({
            'series': last!['series'],
            'attempt': last['attempt'] + 1,
          });
        }
      }
      if (retry != null) {
        final (old, issue) = finding(key, retry, directory);
        _ensure(mode == 'test' && issue['target'] is RowData);
        args.addAll(targetArgs(Directory(directory), issue['target']));
        record.addAll({'target': issue['target'], 'rerunOf': old['id']});
      }
      if (_execute == _runFlutter)
        _ensure(
          _tool(Platform.isWindows ? 'flutter.bat' : 'flutter') != null,
          'sdk',
        );
      if (authorize != null) await authorize();
      _ensure(!closed, 'busy');
      _active = record;
      _stop = Cancellation();
      running = _run(record, args, _stop!);
      return record['id'];
    } finally {
      _launching = false;
    }
  }

  Future<RowData> _run(
    RowData record,
    List<String> args,
    Cancellation stop,
  ) async {
    final watch = Stopwatch()..start();
    final ticker = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => record['seconds'] = watch.elapsedMilliseconds ~/ 100 / 10,
    );
    final package = Directory(record['directory']);
    final outdated = record['mode'] == 'outdated';
    final raw = StringBuffer();
    int? code;
    var status = 'error';
    try {
      final measure = record['mode'] == 'coverage'
          ? CoverageMeasurement(package)
          : null;
      code = await _execute(package, args, stop, (chunk, {required isError}) {
        if (outdated) {
          if (!isError && raw.length <= 4000000) raw.write(chunk);
          return;
        }
        final full = record['output'] + chunk as String;
        if (full.length > 24000) {
          // Redact before discarding the prefix. The cut may otherwise split
          // a credential from its identifying label.
          final clean = redactConsole(full);
          record['truncated'] = true;
          record['output'] = clean.substring(max(0, clean.length - 24000));
        } else {
          record['output'] = full;
        }
      });
      status = stop.cancelled
          ? 'cancelled'
          : code == 0
          ? 'passed'
          : 'failed';
      if (measure != null && status == 'passed') {
        try {
          record['coverage'] = measure.measure();
        } catch (_) {
          status = 'error';
          record['output'] += '\nNo new valid LCOV measurement.';
        }
      }
      if (record['mode'] == 'analyze') {
        final levels = diagnosticLevel
            .allMatches(record['output'])
            .map((m) => m[1]!.toLowerCase())
            .toList();
        record['findings'] = {
          for (final level in ['error', 'warning', 'info'])
            level: levels.where((v) => v == level).length,
        };
      }
      if (outdated && status == 'passed') {
        try {
          _ensure(utf8.encode(raw.toString()).length <= 4000000);
          final changes = versionChanges(raw.toString());
          record['packages'] = changes;
          final message = changes.isEmpty
              ? 'All packages currently.'
              : changes
                    .map(
                      (r) => "${r['name']}  ${r['current']} → ${r['latest']}",
                    )
                    .join('\n');
          record['truncated'] = message.length > 24000;
          record['output'] = message.substring(0, min(24000, message.length));
        } catch (_) {
          status = 'error';
          record['output'] = 'Package data could not be read.';
        }
      }
    } on Cancelled {
      status = 'cancelled';
    } on TimeoutException {
      status = 'timeout';
    } catch (_) {
      status = 'error';
    } finally {
      ticker.cancel();
    }
    final result = <String, dynamic>{
      ...record,
      'status': status,
      'code': code,
      'seconds': double.parse(
        (watch.elapsedMilliseconds / 1000).toStringAsFixed(2),
      ),
      'output': redactConsole(record['output']),
    };
    try {
      _save(result);
      if (_unsaved?['key'] == record['key']) _unsaved = null;
    } catch (_) {
      _unsaved = result;
    } finally {
      _active = null;
    }
    return result;
  }

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final first = await identity(), key = data['key'];
    void scope(RowData actor) {
      if (first['sid'] != actor['sid'] ||
          actor['role'] != 'admin' ||
          !enabled ||
          key is! String ||
          (!(app.desktopMode && data['action'] == 'status') &&
              !app.links().containsKey(key)))
        throw const Denied();
    }

    scope(first);
    _ensure(app.board.projects.containsKey(key));
    String? launched;
    var selected = data['selected'];
    final action = data['action'];
    if (const ['repairApply', 'repairUndo', 'repairPreview'].contains(action)) {
      return _repairAction(key, data, () async => scope(await identity()));
    }
    if (action == 'open' || action == 'source') {
      return _openEditor(key, data, () async => scope(await identity()));
    }
    if (action == 'start' || action == 'rerun') {
      _ensure(
        data['directory'] is String &&
            (action == 'rerun' || data['mode'] is String) &&
            (data['bench'] == null || data['bench'] is RowData),
      );
      final id = await start(
        key,
        action == 'rerun' ? 'test' : data['mode'],
        data['directory'],
        retry: action == 'rerun' ? data : null,
        bench: action == 'start' ? data['bench'] : null,
        authorize: () async => scope(await identity()),
      );
      if (action == 'start') {
        launched = id;
      } else {
        selected = null;
      }
    } else if (action == 'cancel') {
      if (activeKey == key && _active?['id'] == data['id']) _stop?.cancel();
    } else if (action == 'task') {
      final row = await app.inspectFlutter(key);
      final (old, issue) = finding(key, data, row['directory']);
      final points = issue['locations'] as List;
      final title =
          "Flutter · ${issue['category']}" +
          (points.isEmpty ? '' : ' · ${p.basename(points.first["file"])}');
      return app.db.write(() async {
        final actor = await identity();
        scope(actor);
        return {
          'task': await app.board.change({
            'project': key,
            'title': String.fromCharCodes(title.runes.take(140)),
            'description': [
              issue['hint'],
              "Commit ${old['commit']}",
              for (final point in points)
                "${point['file']}:${point['line']}:${point['column']}",
            ].join('\n'),
          }, actor),
        };
      });
    } else {
      _ensure(action == 'status');
    }
    _ensure(selected == null || selected is String);
    final live = activeKey == key
        ? {..._active!, 'output': redactConsole(_active!['output'])}
        : null;
    final unsaved = _unsaved?['key'] == key ? _unsaved : null;
    try {
      final (rows, output) = history(key, selected);
      return {
        'active': live,
        'history': rows,
        'output': output,
        'diagnosis': live != null
            ? null
            : diagnoseCheck(
                rows,
                selected,
                output,
                app.board.projects[key]!['name'],
              ),
        'startIssue': _tool(Platform.isWindows ? 'git.exe' : 'git') == null
            ? 'git'
            : _tool(Platform.isWindows ? 'flutter.bat' : 'flutter') == null
            ? app.container
                  ? 'image'
                  : 'sdk'
            : null,
        if (launched != null) 'launched': launched,
        'busy': activeKey,
        'unsaved': unsaved,
        if (action == 'status') 'undo': _undo(key),
      };
    } on sql.SqliteException {
      return {
        'active': live,
        'history': [],
        'error': 'storage',
        'unsaved': unsaved,
      };
    }
  }

  RowData? _undo(String key) {
    final file = File(p.join(app.db.file.parent.path, 'repairs.sqlite3'));
    if (!file.existsSync() || FileSystemEntity.isLinkSync(file.path))
      return null;
    final db = sql.sqlite3.open(file.path, mode: sql.OpenMode.readOnly);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      final row = db.select(
        'SELECT id,file,line,directory,mode FROM repairs WHERE project=? ORDER BY rowid DESC LIMIT 1',
        [key],
      ).firstOrNull;
      return row == null ? null : RowData.from(row);
    } finally {
      db.close();
    }
  }

  Future<void> close() async {
    closed = true;
    _stop?.cancel();
    await running;
  }
}
