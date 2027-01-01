part of '../../factory_server.dart';

const _badChecks = {'error', 'failed', 'timeout', 'blocked'};
RowData? _benchPlan(RowData? plan) => plan == null
    ? null
    : _projectFields(plan, [
        'branch',
        'mode',
        'minutes',
        'count',
        'minimum',
        'maximum',
        'due',
        'issue',
      ]);

class FlutterMonitor {
  FlutterMonitor(this.app, this.checks);
  final Dashboard app;
  final FlutterChecks checks;
  String get filename => p.join(
    app.db.file.parent.path,
    app.desktopMode ? 'windows-monitor.sqlite3' : 'web-monitor.sqlite3',
  );
  Timer? _timer;
  Future<void>? _pending;
  bool _closed = false;
  String? issue;

  void resume() {
    if (_closed || !checks.enabled || !File(filename).existsSync()) return;
    _timer ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => tick(app.access.now()),
    );
  }

  Future<void> close() async {
    _closed = true;
    _timer?.cancel();
    await checks.close();
    await _pending;
  }

  T _db<T>(T Function(sql.Database db) action) {
    _ensure(!FileSystemEntity.isLinkSync(filename), 'storage');
    final db = sql.sqlite3.open(filename);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('PRAGMA busy_timeout=2000');
      db.execute(
        '''CREATE TABLE IF NOT EXISTS plans(
        project TEXT PRIMARY KEY, directory TEXT, branch TEXT, minutes INTEGER,
        mode TEXT, watch INTEGER, head TEXT, due INTEGER, issue TEXT, revision INTEGER)''',
      );
      db.execute('''CREATE TABLE IF NOT EXISTS bench_plans(
        project TEXT PRIMARY KEY, directory TEXT, branch TEXT, minutes INTEGER,
        mode TEXT, count INTEGER, minimum INTEGER, maximum INTEGER,
        due INTEGER, issue TEXT, revision TEXT)''');
      db.execute('''CREATE TABLE IF NOT EXISTS bench_history(
        id TEXT PRIMARY KEY, project TEXT, directory TEXT, branch TEXT, head TEXT,
        mode TEXT, count INTEGER, passed INTEGER, seconds REAL, started TEXT,
        minimum INTEGER, maximum INTEGER, warning TEXT)''');
      db.execute(
        'CREATE INDEX IF NOT EXISTS bench_project ON bench_history(project, started)',
      );
      return action(db);
    } finally {
      db.close();
    }
  }

  Map<String, RowData> _plans(bool bench) {
    if (!File(filename).existsSync()) return {};
    return _db(
      (db) => {
        for (final row in db.select(
          'SELECT * FROM ${bench ? "bench_plans" : "plans"} ORDER BY due',
        ))
          row['project'] as String: Map<String, dynamic>.from(row),
      },
    );
  }

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() current,
  ) async {
    final user = await current();
    if (user['role'] != 'admin') throw const Denied();
    Future<void> verify() async {
      final actor = await current();
      if (_closed ||
          actor['role'] != 'admin' ||
          actor['sid'] != user['sid'] ||
          actor['name'] != user['name'])
        throw const Denied();
    }

    final key = data['key'], action = data['action'];
    if (action == 'status') return status();
    if (action == 'preview') {
      if (!checks.enabled || key is! String || !app.links().containsKey(key))
        throw const Denied();
      final row = await app.inspectFlutter(key);
      _ensure(!row['branch'].startsWith('HEAD · '), 'changed');
      await verify();
      return _projectFields(row, ['branch', 'directory']);
    }
    final bench = [
      'benchStatus',
      'benchEnable',
      'benchDisable',
    ].contains(action);
    if (key is! String ||
        !(bench
            ? app.board.projects.containsKey(key)
            : ['enable', 'disable'].contains(action)))
      throw const CheckFailure('invalid');
    if (action == 'disable' || action == 'benchDisable') {
      await verify();
      _db(
        (db) => db.execute(
          'DELETE FROM ${bench ? "bench_plans" : "plans"} WHERE project=?',
          [key],
        ),
      );
    } else if (action != 'benchStatus') {
      if (!checks.enabled) throw const Denied();
      final minutes = data['minutes'], mode = data['mode'];
      _ensure(minutes is int && mode is String);
      if (bench) {
        _ensure(
          ['analyze', 'test'].contains(mode) &&
              [60, 360, 720, 1440, 10080].contains(minutes) &&
              data['count'] is int &&
              [3, 5, 10].contains(data['count']) &&
              data['minimum'] is int &&
              data['minimum'] >= 1 &&
              data['minimum'] <= 100 &&
              data['maximum'] is int &&
              data['maximum'] >= 0 &&
              data['maximum'] <= 1800,
        );
      } else {
        _ensure(
          ['analyze', 'test', 'both'].contains(mode) &&
              [15, 30, 60, 180, 360, 720, 1440].contains(minutes) &&
              data['watch'] is bool,
        );
      }
      final row = await app.inspectFlutter(key);
      _ensure(
        data['branch'] == row['branch'] &&
            data['directory'] == row['directory'] &&
            !row['branch'].startsWith('HEAD · '),
        'changed',
      );
      if (bench)
        _ensure(row['changes'] == 0 && row['commit'] != '(initial)', 'dirty');
      await verify();
      final due = app.access.now() + minutes * 60;
      final fields = [key, row['directory'], row['branch'], minutes, mode];
      _db((db) {
        if (bench) {
          db.execute(
            'INSERT OR REPLACE INTO bench_plans VALUES (?,?,?,?,?,?,?,?,?,NULL,?)',
            [
              ...fields,
              data['count'],
              data['minimum'],
              data['maximum'],
              due,
              _identifier(),
            ],
          );
        } else {
          db.execute(
            'INSERT OR REPLACE INTO plans VALUES (?,?,?,?,?,?,?,?,NULL,?)',
            [
              ...fields,
              data['watch'] ? 1 : 0,
              row['commit'],
              due,
              DateTime.now().microsecondsSinceEpoch * 1000 +
                  Random.secure().nextInt(1000),
            ],
          );
        }
      });
      resume();
    }
    if (!bench) return status();
    return {
      'plan': _benchPlan(_plans(true)[key]),
      'history': _db(
        (db) => [
          for (final row in db.select(
            '''SELECT branch, head, mode, count, passed, seconds, started,
        minimum, maximum, warning FROM bench_history WHERE project=? ORDER BY rowid DESC''',
            [key],
          ))
            Map<String, dynamic>.from(row),
        ],
      ),
    };
  }

  Future<void> tick(int now) {
    if (_closed || !checks.enabled || checks.busy || _pending != null)
      return Future.value();
    return _pending = _tick(now)
        .then<void>(
          (_) {
            issue = null;
          },
          onError: (Object _) {
            issue = 'storage';
          },
        )
        .whenComplete(() {
          _pending = null;
        });
  }

  Future<void> _tick(int now) async {
    for (final bench in [true, false]) {
      final table = bench ? 'bench_plans' : 'plans';
      for (final plan in _plans(bench).values) {
        if (_closed || checks.busy) return;
        final key = plan['project'] as String;
        void mark(String? code) => _db(
          (db) => db.execute(
            'UPDATE $table SET issue=? WHERE project=? AND revision=?',
            [code, key, plan['revision']],
          ),
        );
        try {
          if (now < plan['due'] && (bench || plan['watch'] != 1)) continue;
          if (bench) {
            await _series(plan, now);
            continue;
          }
          final row = await app.inspectFlutter(key);
          _ensure(
            row['branch'] == plan['branch'] &&
                row['directory'] == plan['directory'],
            'changed',
          );
          if (now < plan['due'] && row['commit'] == plan['head']) {
            if (plan['issue'] != null) mark(null);
            continue;
          }
          final trigger = row['commit'] != plan['head'] && plan['watch'] == 1
              ? 'commit'
              : 'timer';
          final modes = plan['mode'] == 'both'
              ? ['analyze', 'test']
              : [plan['mode'] as String];
          for (final (i, mode) in modes.indexed) {
            if (_closed) return;
            await checks.start(
              key,
              mode,
              row['directory'],
              trigger: trigger,
              expected: (row['branch'], row['commit']),
              authorize: () async {
                _ensure(
                  !_closed &&
                      _claim(plan, now, first: i == 0, head: row['commit']),
                  'superseded',
                );
              },
            );
            final result = await checks.running;
            if (result?['status'] == 'cancelled') break;
          }
        } on CheckFailure catch (e) {
          if (e.code == 'busy') return;
          if (e.code != 'superseded') mark(e.code);
        } catch (_) {
          mark(bench ? 'storage' : 'unreadable');
        }
      }
    }
  }

  // A single conditional update claims this slot across dashboard processes.
  bool _claim(RowData plan, int now, {required bool first, String? head}) =>
      _db((db) {
        final table = head == null ? 'bench_plans' : 'plans';
        final identity = [plan['project'], plan['revision']];
        if (!first)
          return db
              .select(
                'SELECT 1 FROM $table WHERE project=? AND revision=?',
                identity,
              )
              .isNotEmpty;
        final due = now + plan['minutes'] * 60;
        if (head == null) {
          db.execute(
            'UPDATE bench_plans SET due=?,issue=NULL WHERE project=? AND revision=? AND due=?',
            [due, ...identity, plan['due']],
          );
        } else {
          db.execute(
            'UPDATE plans SET due=?,head=?,issue=NULL WHERE project=? AND revision=? AND due=? AND head=?',
            [due, head, ...identity, plan['due'], plan['head']],
          );
        }
        return db.updatedRows == 1;
      });

  Future<void> _series(RowData plan, int now) async {
    final key = plan['project'] as String;
    if (!_claim(plan, now, first: true)) return;
    final row = await app.inspectFlutter(key);
    final options = <String, dynamic>{'count': plan['count']};
    final results = <RowData>[];
    for (var i = 0; i < plan['count']; i++) {
      if (_closed) return;
      final id = await checks.start(
        key,
        plan['mode'],
        plan['directory'],
        trigger: 'scheduledBench',
        bench: options,
        expected: (plan['branch'], row['commit']),
        authorize: () async {
          _ensure(!_closed && _claim(plan, now, first: false), 'superseded');
        },
      );
      await checks.running;
      final result = checks
          .history(key, null)
          .$1
          .firstWhereOrNull((r) => r['id'] == id);
      _ensure(result != null, 'storage');
      _ensure(
        ['passed', 'failed'].contains(result!['status']),
        result['status'],
      );
      results.add(result);
      options['previous'] = id;
    }
    _db((db) {
      db.execute('BEGIN IMMEDIATE');
      final group = [
        key,
        plan['directory'],
        plan['branch'],
        plan['mode'],
        plan['count'],
      ];
      final previous = db.select(
        '''SELECT passed FROM bench_history WHERE project=? AND directory=?
        AND branch=? AND mode=? AND count=? ORDER BY rowid DESC LIMIT 1''',
        group,
      ).firstOrNull;
      final passed = results.where((r) => r['status'] == 'passed').length;
      final seconds = double.parse(
        results.map((r) => r['seconds'] as num).average.toStringAsFixed(4),
      );
      final reasons = [
        if (passed * 100 < plan['minimum'] * plan['count'])
          'Quota under target',
        if (plan['maximum'] != 0 && seconds > plan['maximum'])
          'Duration over time',
        if (previous != null && passed < previous['passed'])
          'Success rate decreased',
      ];
      db.execute(
        'INSERT INTO bench_history VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)',
        [
          results.first['series'],
          ...group.take(3),
          results.first['commit'],
          ...group.skip(3),
          passed,
          seconds,
          results.first['started'],
          plan['minimum'],
          plan['maximum'],
          reasons.join(' · '),
        ],
      );
      db.execute(
        'DELETE FROM bench_history WHERE project=? AND rowid NOT IN (SELECT rowid FROM bench_history WHERE project=? ORDER BY rowid DESC LIMIT 10000)',
        [key, key],
      );
      db.execute('COMMIT');
    });
  }

  RowData status() {
    final links = app.links(), plans = _plans(false), benchmarks = _plans(true);
    final archived = File(filename).existsSync()
        ? _db(
            (db) => db
                .select('SELECT DISTINCT project FROM bench_history')
                .map((r) => r['project'] as String)
                .toSet(),
          )
        : <String>{};
    final keys = <String>{
      ...links.keys,
      ...plans.keys,
      ...benchmarks.keys,
      if (app.desktopMode) ...app.board.projects.keys,
    };
    final groups = <String, List<RowData>>{};
    for (final record in checks.summaries(keys)) {
      if (record['mode'] == 'coverage') record['mode'] = 'test';
      (groups[record['key']] ??= []).add(record);
    }
    for (final report in recentRuns(app.runs)) {
      final key = report['project'] as String;
      for (final step in report['steps'] ?? []) {
        if (!['flutter test', 'flutter analyze'].contains(step['name']) ||
            step['status'] == 'skipped')
          continue;
        final stamp = report['recordedAt']
            .replaceFirst(' ', 'T')
            .replaceFirst(' UTC', '+00:00');
        (groups[key] ??= []).add({
          'mode': step['name'].split(' ').last,
          'trigger': 'report',
          'seconds': step['seconds'] ?? 0,
          'started': stamp,
          'commit': report['head'],
          'status': step['status'] == 'repaired' ? 'passed' : step['status'],
        });
        keys.add(key);
      }
    }
    final rows = <RowData>[];
    for (final key in keys.sorted()) {
      final project = app.board.projects[key];
      if (project == null || !project['type'].startsWith('flutter-')) continue;
      final records = groups[key] ?? <RowData>[];
      final plan = plans[key];
      if (records.isEmpty &&
          !links.containsKey(key) &&
          plan == null &&
          !benchmarks.containsKey(key) &&
          !archived.contains(key))
        continue;
      final runs = records
          .where((r) => ['analyze', 'test'].contains(r['mode']))
          .sortedBy<String>((r) => r['started'])
          .reversed
          .take(50);
      final deps = records.firstWhereOrNull((r) => r['mode'] == 'outdated');
      final path = links[key];
      String? folder;
      if (path != null) {
        final dir = Directory(
          p.normalize(p.join(path, project['directory'] ?? '.')),
        );
        folder = dir.existsSync() ? dir.resolveSymbolicLinksSync() : dir.path;
      }
      rows.add({
        'key': key,
        'history': records.any((r) => r['trigger'] != 'report'),
        'repository': project['repository'],
        'directory': folder,
        'plan': plan == null
            ? null
            : _projectFields(plan, [
                'mode',
                'minutes',
                'watch',
                'due',
                'branch',
                'issue',
              ]),
        'benchmark': _benchPlan(benchmarks[key]),
        'benchmarkHistory': archived.contains(key),
        'active': checks.activeKey == key ? checks.activeMode : null,
        'passed': runs.where((r) => r['status'] == 'passed').length,
        'failed': runs.where((r) => _badChecks.contains(r['status'])).length,
        'cancelled': runs.where((r) => r['status'] == 'cancelled').length,
        'seconds': double.parse(
          runs.map((r) => r['seconds'] as num).sum.toStringAsFixed(1),
        ),
        'last': runs.isEmpty
            ? null
            : _projectFields(runs.first, [
                'started',
                'commit',
                'mode',
                'status',
                'trigger',
              ]),
        'dependencies': deps == null
            ? null
            : _projectFields(deps, ['started', 'status', 'packages']),
      });
    }
    return {'rows': rows, 'tools': checks.enabled, 'issue': issue};
  }
}
