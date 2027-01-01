part of '../../factory_server.dart';

String _asUtc(String stamp) =>
    stamp.replaceFirst(' ', 'T').replaceFirst(' UTC', '+00:00');

Iterable<RowData> reportEvents(RowData report) sync* {
  final base = {
    'started': _asUtc(report['recordedAt']),
    'commit': report['head'],
    'source': 'report',
  };
  final seen = <String>{};
  for (final step in ((report['steps'] ?? []) as List).reversed) {
    final name = step['name'];
    if (!['flutter test', 'flutter analyze'].contains(name) ||
        step['status'] == 'skipped' ||
        !seen.add(name))
      continue;
    var status = step['status'];
    if (name == 'flutter test' &&
        status == 'failed' &&
        report['diagnosis'] == 'coverage' &&
        step['exitCode'] == 0)
      status = 'passed';
    yield {...base, 'mode': name.split(' ').last, 'status': status};
  }
  if (report['coverage'] != null)
    yield {
      ...base,
      'mode': 'coverageReport',
      'coverage': report['coverage'],
      'status': 'passed',
    };
}

RowData qualitySummary(List<RowData> rows, DateTime now) {
  final checks = <String, RowData>{}, days = <String, RowData>{};
  RowData? packages, coverage, findings;
  // [now] comes from a clock with whole seconds, stored checks are finer.
  final end = now.add(const Duration(seconds: 1));
  final cutoff = now.toUtc().subtract(const Duration(days: 30));
  final today = now.toUtc().toIso8601String().substring(0, 10);
  final records = rows
      .map((r) => (DateTime.parse(r['started']).toUtc(), r))
      .toList();
  mergeSort(records, compare: (a, b) => b.$1.compareTo(a.$1));
  for (final (date, row) in records) {
    if (!date.isBefore(end)) continue;
    final status = row['status'];
    var mode = row['mode'];
    final meta = {
      'commit': (row['commit'] as String? ?? '').split('').take(12).join(),
      'started': row['started'],
      'dirty': _present(row['changes']),
      'source': row['source'] ?? 'local',
    };
    if (mode == 'outdated') {
      if (packages == null && status == 'passed') {
        final direct = ((row['packages'] ?? []) as List)
            .where((p) => p['direct'] == true)
            .toList();
        packages = {
          ...meta,
          'count': direct.length,
          'names': [for (final pkg in direct.take(8)) pkg['name']],
        };
      }
      continue;
    }
    if (coverage == null && _present(row['coverage'])) {
      coverage = {
        ...meta,
        ..._projectFields(row['coverage'], ['covered', 'total', 'minimum']),
      };
    }
    if (mode == 'coverage') mode = 'test';
    if (!['test', 'analyze'].contains(mode) || status == 'cancelled') continue;
    if (!checks.containsKey(mode)) {
      checks[mode] = {...meta, 'status': status};
      if (mode == 'analyze' && row['findings'] != null)
        findings = {
          ...row['findings'] as RowData,
          'truncated': _present(row['truncated']),
        };
    }
    final day = date.toIso8601String().substring(0, 10);
    if (DateTime.parse('${today}T00:00:00Z')
            .difference(DateTime.parse('${day}T00:00:00Z'))
            .inDays <
        30) {
      final stats = days.putIfAbsent(
        day,
        () => {'passed': 0, 'failed': 0, 'other': 0},
      );
      final bucket = switch (status) {
        'passed' || 'repaired' => 'passed',
        'failed' => 'failed',
        _ => 'other',
      };
      stats[bucket]++;
    }
  }
  final metrics = [...checks.values, ?coverage];
  final reasons = [
    for (final (mode, title) in [('test', 'Tests'), ('analyze', 'Analysis')])
      if (!['passed', 'failed', 'repaired'].contains(checks[mode]?['status']))
        '$title open',
    if (coverage == null || coverage['total'] is! int || coverage['total'] <= 0)
      'Coverage missing',
    if (metrics.any((m) => m['dirty'])) 'Local changes',
    if (metrics.any((m) => !RegExp(r'^[a-f0-9]{12}$').hasMatch(m['commit'])))
      'Commit unknown',
    if (metrics.map((m) => m['commit']).toSet().length > 1) 'Different Commits',
    if (metrics.any((m) => DateTime.parse(m['started']).isBefore(cutoff)))
      'Older than 30 Days',
  ];
  double? score;
  if (reasons.isEmpty) {
    final points =
        (checks['test']!['status'] == 'failed' ? 0 : 40) +
        (checks['analyze']!['status'] == 'failed' ? 0 : 30);
    final raw =
        points +
        30 * (coverage!['covered'] as int) / (coverage['total'] as int);
    final scaled = raw * 10;
    score = scaled - scaled.floor() == 0.5 && scaled.floor().isEven
        ? scaled.floor() / 10
        : double.parse(raw.toStringAsFixed(1));
  }
  return {
    'checks': checks,
    'coverage': coverage,
    'days': days,
    'score': score,
    'reasons': reasons,
    'packages': packages,
    'findings': findings,
  };
}

class ProjectOverview {
  ProjectOverview(this.app, {this.read});
  final Dashboard app;
  final GitHubReader? read;
  final _local = <String, (String, RowData)>{};
  final _remote = <String, RowData>{};
  Future<void>? running;
  bool _failed = false;
  Future<void> _refresh(
    Map<String, String> links,
    List<String> targets,
    GitHubView github,
  ) async {
    try {
      for (final entry in links.entries) {
        try {
          _local[entry.key] = (
            entry.value,
            await app._inspectFlutter(entry.key, allowInitial: true),
          );
        } catch (_) {
          _local[entry.key] = (entry.value, {'error': true});
        }
      }
      final fresh = await github.counts(targets, read: read);
      for (final key in targets) {
        final old = _remote[key];
        _remote[key] =
            fresh[key] ??
            (old?['fetchedAt'] == null
                ? {'status': 'unavailable'}
                : {...old!, 'status': 'stale'});
      }
    } catch (_) {
      _failed = true;
    }
  }

  Future<RowData> handle(RowData data, RowData actor) async {
    final action = data['action'];
    _ensure(
      _keys(data, {'action'}) &&
          ['status', 'refresh', 'quality'].contains(action),
    );
    final admin = actor['role'] == 'admin';
    final projects = <String, RowData>{
      for (final e in app.board.projects.entries)
        if (e.value['type'].startsWith('flutter-') &&
            (admin || actor['projects'].contains(e.key)))
          e.key: e.value,
    };
    final github = app.githubFor(actor);
    final targets = projects.keys.where(github.enabled).toList();
    final links = <String, String>{
      if (admin)
        for (final link in app.links().entries)
          if (projects.containsKey(link.key)) link.key: link.value,
    };
    final history = <String, List<RowData>>{
      for (final key in projects.keys) key: [],
    };
    var historyError = false;
    if (admin) {
      try {
        for (final row in app.checks.summaries(
          (app.desktopMode ? projects.keys : links.keys).toSet(),
        )) {
          history[row['key']]!.add(row);
        }
      } catch (_) {
        historyError = true;
      }
    }
    final runs = (await app._reports.read()).where(
      (report) => projects.containsKey(report['project']),
    );
    final reports = <String, RowData>{};
    final modes = <String, RowData>{};
    if (action == 'quality') {
      for (final report in runs) {
        history[report['project']]!.addAll(reportEvents(report));
      }
      final debt = <String, List<RowData>>{
        for (final key in projects.keys) key: [],
      };
      final visible = await app.board.read(actor);
      for (final task in visible['tasks']) {
        final key = task['project'];
        if (!projects.containsKey(key) ||
            task['archived'] == true ||
            task['state'] == 'done')
          continue;
        final labels = [task['category'], ...task['labels']];
        if (labels.any(
          (v) => const {
            'tech-debt',
            'technical-debt',
            'technische-schulden',
            'technikschulden',
          }.contains(v.trim().toLowerCase().split(RegExp(r'\s+')).join('-')),
        )) {
          debt[key]!.add(_projectFields(task, ['id', 'title', 'priority']));
        }
      }
      final now = DateTime.fromMillisecondsSinceEpoch(
        app.access.now() * 1000,
        isUtc: true,
      );
      return {
        'rows': [
          for (final e in projects.entries)
            {
              'key': e.key,
              'repository': e.value['repository'],
              'debt': debt[e.key],
              'directory': !app.checks.enabled || links[e.key] == null
                  ? null
                  : p.normalize(
                      p.join(links[e.key]!, e.value['directory'] ?? '.'),
                    ),
              ...qualitySummary(history[e.key]!, now),
            },
        ],
        'today': now.toIso8601String().substring(0, 10),
        'historyError': historyError,
      };
    }
    for (final e in history.entries) {
      final byMode = modes[e.key] = <String, dynamic>{};
      for (final row in e.value) {
        final mode = row['mode'] == 'coverage' ? 'test' : row['mode'];
        if (!['analyze', 'test'].contains(mode)) continue;
        byMode.putIfAbsent(
          mode,
          () => _projectFields(row, [
            'status',
            'started',
            'commit',
            'changes',
            'seconds',
          ]),
        );
      }
    }
    for (final report in runs) {
      final key = report['project'];
      reports.putIfAbsent(
        key,
        () => _projectFields(report, ['head', 'recordedAt', 'status']),
      );
      final stamp = _asUtc(report['recordedAt']);
      for (final step in report['steps']) {
        if (!['flutter test', 'flutter analyze'].contains(step['name']) ||
            step['status'] == 'skipped')
          continue;
        final mode = step['name'].split(' ').last;
        final before = modes[key]![mode];
        if (before == null ||
            (before['started'] as String).compareTo(stamp) < 0) {
          modes[key]![mode] = {
            'status': step['status'],
            'started': stamp,
            'commit': report['head'],
            'changes': 0,
            'source': 'report',
          };
        }
      }
    }
    if (action == 'refresh' && running == null) {
      _failed = false;
      running = _refresh(links, targets, github).whenComplete(() {
        running = null;
      });
    }
    return {
      'rows': [
        for (final e in projects.entries)
          {
            'key': e.key,
            'repository': e.value['repository'],
            'available': e.value['available'] ?? true,
            'github': !targets.contains(e.key)
                ? {'status': 'disabled'}
                : _remote[e.key] ??
                      {'status': running != null ? 'pending' : 'unavailable'},
            'local': links[e.key] == null
                ? null
                : _local[e.key]?.$1 == links[e.key]
                ? _local[e.key]!.$2
                : {'pending': true},
            'checks': modes[e.key],
            'report': reports[e.key],
            'active': admin && app.checks.activeKey == e.key
                ? app.checks.activeMode
                : null,
          },
      ],
      'running': running != null,
      'tools': admin && app.checks.enabled,
      'configured': links.isNotEmpty,
      'failed': _failed || historyError,
    };
  }
}
