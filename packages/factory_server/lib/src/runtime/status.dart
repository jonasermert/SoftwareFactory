part of '../../factory_server.dart';

List<RowData> _alerts(Directory state, Set<String> projects, bool desktop) {
  final alerts = <RowData>[];
  void read(String name, String query, void Function(sql.Row) add) {
    final path = p.join(state.path, name);
    if (FileSystemEntity.isLinkSync(path) || !File(path).existsSync()) return;
    final db = sql.sqlite3.open(path, mode: sql.OpenMode.readOnly);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      for (final row in db.select(query)) {
        add(row);
      }
    } finally {
      db.close();
    }
  }

  try {
    read(
      'flutter-checks.sqlite3',
      'SELECT project,summary FROM checks ORDER BY rowid DESC',
      (row) {
        if (!projects.contains(row['project'])) return;
        final data = jsonDecode(row['summary']);
        if (data['key'] != row['project'] ||
            data['target'] != null && data['target'] != '' ||
            data['scheduled'] == true ||
            !['error', 'failed', 'timeout', 'blocked'].contains(data['status']))
          return;
        alerts.add({
          for (final k in ['key', 'id', 'mode', 'started', 'status'])
            k: data[k],
        });
      },
    );
    read(
      desktop ? 'windows-monitor.sqlite3' : 'web-monitor.sqlite3',
      "SELECT id,project AS key,mode,started,warning,passed,count,seconds FROM bench_history WHERE warning!='' ORDER BY rowid DESC",
      (row) {
        if (projects.contains(row['key']))
          alerts.add({...row, 'status': 'warning'});
      },
    );
    alerts.sort((a, b) => b['started'].compareTo(a['started']));
    return alerts.take(20).toList();
  } on Exception {
    return [];
  }
}

const _stageNames = {
  'Untersuchung': 'Investigation',
  'Ursache erkannt': 'Cause recognised',
  'Beobachtung': 'Observation',
  'Behoben': 'Fixed',
};
const _severityNames = {
  'gering': 'low',
  'hoch': 'high',
  'kritisch': 'critical',
};
Future<Map<String, bool?>> _probeServices(Dashboard dashboard, int port) async {
  final components = <String, bool?>{
    'catalog': dashboard.board.projects.isNotEmpty,
    'reports': null,
    'flutter': dashboard.checks.enabled
        ? _tool(Platform.isWindows ? 'flutter.bat' : 'flutter') != null
        : null,
    'scheduler': dashboard.checks.enabled && dashboard.monitor._timer != null
        ? dashboard.monitor._timer!.isActive && dashboard.monitor.issue == null
        : null,
  };
  if (port == 0) {
    final probe = await dashboard.handler(0)(
      Request(
        'GET',
        Uri.parse('http://127.0.0.1:0/api/health'),
        headers: {'host': '127.0.0.1:0'},
      ),
    );
    components['api'] = probe.statusCode == 200;
  } else {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2)
      ..findProxy = (_) => 'DIRECT';
    try {
      final request = await client.getUrl(
        Uri.http('127.0.0.1:$port', '/api/health'),
      );
      final response = await (request..followRedirects = false).close().timeout(
        const Duration(seconds: 2),
      );
      components['api'] =
          response.statusCode == 200 &&
          (await utf8.decoder.bind(response).join()).contains('"ok"');
    } on Exception {
      components['api'] = false;
    } finally {
      client.close(force: true);
    }
  }
  try {
    final path = dashboard.db.file.path;
    if (FileSystemEntity.isLinkSync(path)) throw const FormatException();
    final db = sql.sqlite3.open(path, mode: sql.OpenMode.readOnly);
    try {
      db.execute('PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=1000');
      db.select('SELECT id FROM tasks LIMIT 1');
    } finally {
      db.close();
    }
    components['board'] = true;
  } on Exception {
    components['board'] = false;
  }
  try {
    if (dashboard.runs.existsSync()) {
      dashboard.runs.listSync(followLinks: false);
      components['reports'] = true;
    }
  } on Exception {
    components['reports'] = false;
  }
  return components;
}

class _StatusSampler {
  _StatusSampler(this.dashboard);
  final Dashboard dashboard;
  Timer? timer;
  int port = 0;
  DateTime? last;
  Future<Map<String, bool?>>? probe;
  Future<void>? tick;
  Future<Map<String, bool?>> read(int currentPort, DateTime now) {
    if (probe == null ||
        currentPort != port ||
        now.difference(last!).inSeconds >= 60 ||
        now.isBefore(last!)) {
      port = currentPort;
      last = now;
      probe = _probeServices(dashboard, port);
    }
    return probe!;
  }

  void start(int bound) {
    port = bound;
    void sample() {
      tick ??= serviceStatus(dashboard, bound).then<void>((_) {}).whenComplete(
        () {
          tick = null;
        },
      );
    }

    sample();
    timer ??= Timer.periodic(const Duration(minutes: 1), (_) => sample());
  }

  Future<void> close() async {
    timer?.cancel();
    await tick;
  }
}

Future<RowData> serviceStatus(Dashboard dashboard, int port) async {
  final sampler = dashboard._sampler;
  final components = await sampler.read(port, DateTime.now().toUtc());
  final time = sampler.last!, history = <String, RowData>{};
  final minute = time.millisecondsSinceEpoch ~/ 60000;
  final day = time.toIso8601String().substring(0, 10);
  final result = <String, dynamic>{
    'at': time.toIso8601String().substring(0, 19) + '+00:00',
    'components': components,
    'history': history,
    'incidents': [],
    'stored': true,
  };
  try {
    final path = p.join(
      dashboard.db.file.parent.path,
      port == 0 ? 'desktop-status.db' : 'web-status.db',
    );
    if (FileSystemEntity.isLinkSync(path)) throw const FormatException();
    final db = sql.sqlite3.open(path);
    try {
      db.execute(
        'PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=1000; BEGIN IMMEDIATE; CREATE TABLE IF NOT EXISTS days(day TEXT,component TEXT,passed INTEGER,total INTEGER,last INTEGER,PRIMARY KEY(day,component)); CREATE TABLE IF NOT EXISTS incidents(component TEXT,started INTEGER,ended INTEGER,PRIMARY KEY(component,started))',
      );
      for (final entry in components.entries) {
        final key = entry.key, ok = entry.value;
        if (ok == null) continue;
        db.execute(
          'INSERT INTO days VALUES(?,?,?,1,?) ON CONFLICT(day,component) DO UPDATE SET passed=passed+excluded.passed,total=total+1,last=excluded.last WHERE last<excluded.last',
          [day, key, ok ? 1 : 0, minute],
        );
        if (db.updatedRows == 0) continue;
        if (ok) {
          db.execute(
            'UPDATE incidents SET ended=? WHERE component=? AND ended IS NULL',
            [minute * 60, key],
          );
        } else {
          db.execute(
            'INSERT INTO incidents SELECT ?,?,NULL WHERE NOT EXISTS(SELECT 1 FROM incidents WHERE component=? AND ended IS NULL)',
            [key, minute * 60, key],
          );
        }
      }
      final cutoff = time
          .subtract(const Duration(days: 89))
          .toIso8601String()
          .substring(0, 10);
      db.execute('DELETE FROM days WHERE day<?', [cutoff]);
      db.execute('DELETE FROM incidents WHERE ended<?', [
        DateTime.parse('${cutoff}T00:00:00Z').millisecondsSinceEpoch ~/ 1000,
      ]);
      for (final row in db.select('SELECT * FROM days')) {
        if (components.containsKey(row['component']))
          (history[row['component']] ??= {})[row['day']] = [
            row['passed'],
            row['total'],
          ];
      }
      result['incidents'] = [
        for (final row in db.select(
          'SELECT * FROM incidents ORDER BY ended IS NULL DESC,started DESC LIMIT 100',
        ))
          if (components.containsKey(row['component']))
            {
              'component': row['component'],
              'start': row['started'],
              'end': row['ended'],
            },
      ];
      db.execute('COMMIT');
    } finally {
      db.close();
    }
  } on Exception {
    result['stored'] = false;
  }
  try {
    final rows = await dashboard.db.rows(
      "SELECT body FROM operations WHERE kind='bulletin' ORDER BY rowid DESC LIMIT 50",
    );
    result['bulletins'] = [
      for (final data in rows.map((r) => jsonDecode(r['body'])))
        {
          for (final k in ['component', 'published', 'at']) k: data[k],
          'stage': _stageNames[data['stage']] ?? data['stage'],
          'severity': _severityNames[data['severity']] ?? data['severity'],
        },
    ];
  } on Exception {
    result['bulletins'] = [];
  }
  return result;
}
