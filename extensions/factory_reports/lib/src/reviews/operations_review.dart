part of '../../lab.dart';

_Map componentStatus(_Map data) {
  final num start = data['start'], end = data['end'], ttl = data['ttl'];
  _check(start < end && ttl > 0, 'invalid interval');
  final components = <String, _Map>{},
      services = <String, List>{},
      public = <_Map>[];
  for (final e in _entries(data['components'])) {
    final String owner = e.value['owner'];
    _check(owner.trim().isNotEmpty);
    final points = (e.value['points'] as List).sorted(
      (a, b) => (a[0] as num).compareTo(b[0]),
    );
    final duration = <String, num>{'up': 0, 'down': 0};
    for (final (i, point) in points.indexed) {
      final [num at, String status] = point as List;
      _check(['up', 'down', 'unknown'].contains(status));
      final num next = i + 1 < points.length ? points[i + 1][0] : end;
      _check(i + 1 == points.length || next != at, 'duplicate timestamp');
      final stop = min(end, min(next, at + ttl));
      if (duration.containsKey(status))
        duration[status] = duration[status]! + max(0, stop - max(at, start));
    }
    final measured = duration['up']! + duration['down']!;
    components[e.key] = {
      ...duration,
      'owner': owner,
      'unknown': end - start - measured,
      'availability': measured == 0 ? null : duration['up']! / measured,
    };
  }
  for (final row in data['incidents']) {
    for (final key in row['components']) {
      for (final feature in data['components'][key]['features']) {
        final ids = services[feature] ??= [];
        if (!ids.contains(row['id'])) ids.add(row['id']);
      }
    }
    final a = row['approval'];
    if (_present(row['public']) &&
        a?['text'] == row['public'] &&
        (a['reviewer'] as String? ?? '').trim().isNotEmpty &&
        a['confirmed'] == true &&
        start <= a['at'] &&
        a['at'] <= end) {
      public.add({'text': row['public'], 'at': a['at']});
    }
  }
  return {
    'internal': {'components': components, 'affected': services},
    'public': public,
  };
}

_Map errorGroups(_Map data) {
  final String previous = data['previous'], current = data['current'];
  _check(
    previous.isNotEmpty && current.isNotEmpty && previous != current,
    'two builds required',
  );
  final grouped = <String, Map<String, Set>>{}, unknown = <int>[];
  final frame = RegExp(
    r'^([a-zA-Z0-9_]+(?:[.][\p{L}\p{N}_]+)*[.]dart)(?::\d+){0,2}$',
    unicode: true,
  );
  String label(String s) {
    _check(
      RegExp(r'^[A-Za-z0-9_.-]{1,80}$').hasMatch(s),
      'use anonymous identifiers',
    );
    return s;
  }

  for (final (i, row) in (data['events'] as List).indexed) {
    final build = row['build'];
    if ((build != previous && build != current) || !_present(row['session'])) {
      unknown.add(i);
      continue;
    }
    final table = data['symbols']?[build];
    final normalized = <String?>[];
    for (final raw in row['frames']) {
      final String value = table?[raw] ?? raw;
      final file = value.split('?').first.replaceAll('\\', '/').split('/').last;
      normalized.add(frame.firstMatch(file)?[1]);
    }
    if (!normalized.any((s) => s != null)) {
      unknown.add(i);
      continue;
    }
    final signature = _digestJson([
      label(row['type']),
      label(row['component']),
      row['async'] == true,
      normalized,
    ]);
    ((grouped[signature] ??= {})[build] ??= <dynamic>{}).add(row['session']);
  }
  final results = <_Map>[];
  for (final key in grouped.keys.sorted()) {
    final before = grouped[key]![previous]?.length ?? 0,
        after = grouped[key]![current]?.length ?? 0;
    final proof = data['tests']?[key];
    results.add({
      'signature': key,
      'previous': before,
      'current': after,
      'new': after > 0 && before == 0,
      'regressionConfirmed':
          after == 0 &&
          _present(proof?['id']) &&
          _equal.equals(proof['before'], [previous, 'failed']) &&
          _equal.equals(proof['after'], [current, 'passed']),
    });
  }
  return {'groups': results, 'unassigned': unknown};
}

_Map githubReviewState(_Map data) {
  final _Map issue = data['issue'], prs = data['prs'];
  final active = {
    for (final e in prs.entries)
      if (e.value['merged'] == false) e.key: e.value,
  };
  _check(prs.values.every((r) => r['merged'] is bool));
  final graph = <String, dynamic>{}, reviews = <String, _Map>{};
  for (final e in active.entries) {
    final row = e.value;
    final String head = row['head'], base = row['base'];
    graph[e.key] = [
      base,
      row['commits'],
      [
        for (final id in row['after'])
          if (active.containsKey(id) || !prs.containsKey(id)) id,
      ],
    ];
    final checks = <String, _Map>{};
    for (final source in ['checks', 'statuses']) {
      for (final item in row[source]) {
        if (item['sha'] != head) continue;
        final name = '$source/${item['name']}';
        if (checks.containsKey(name) &&
            checks[name]!['sequence'] >= item['sequence'])
          continue;
        final early =
            source == 'checks' &&
            item['state'] == 'failure' &&
            _equal.equals(item['steps'], []);
        checks[name] = {
          'state': early ? 'before_steps' : item['state'],
          'sequence': item['sequence'],
        };
      }
    }
    final proofs = [
      for (final item in row['tests'])
        if (item['sha'] == head &&
            item['exit'] is int &&
            item['exit'] == 0 &&
            _present(item['command']))
          '- ${item['command']}',
    ];
    reviews[e.key] = {
      'baseOK':
          base == data['main'] ||
          row['after'].contains(base) && active.containsKey(base),
      'missing': [
        for (final k in row['required'])
          if (checks[k]?['state'] != 'success') k,
      ],
      'contexts': checks,
      'staleReview': head.isEmpty || head != row['reviewed'],
      'description':
          '## Tested stand\n$head\n\n## Tests\n${proofs.isEmpty ? 'No confirmed test runs.' : proofs.join('\n')}',
    };
  }
  return {
    'issue': _collaboration(433, issue),
    'possibleDuplicates': _collaboration(432, {
      'title': issue['local']['title'],
      'component': issue['component'],
      'signature': issue['signature'],
      'issues': issue['candidates'],
    }),
    'graph': graph,
    'plan': _prOrder(graph),
    'reviews': reviews,
  };
}

String _scopePath(String path, {bool strict = false}) {
  final parts = path.split('/');
  _check(
    !path.startsWith('/') &&
        !parts.contains('..') &&
        !path.contains('\\') &&
        (!strict ||
            !path.contains(':') && !parts.any((s) => s.isEmpty || s == '.')),
    'relative path',
  );
  final result = parts.where((s) => s.isNotEmpty && s != '.').join('/');
  _check(result.isNotEmpty);
  return result;
}

bool _coversPath(String base, String file) =>
    file == base || file.startsWith('$base/');

_Map integrationWaves(_Map data) {
  final _Map tasks = data['tasks'];
  final done = _strings(data['merged']).toSet(),
      blocked = <String, _Map>{},
      waves = <List<String>>[];
  final pending = tasks.keys.where((k) => !done.contains(k)).sorted();
  final paths = <String, List<String>>{};
  bool overlap(String left, String right) {
    final List other = tasks[right]['contracts'];
    return (tasks[left]['contracts'] as List).any(other.contains) ||
        paths[left]!.any(
          (x) =>
              paths[right]!.any((y) => _coversPath(x, y) || _coversPath(y, x)),
        );
  }

  for (final key in pending) {
    final row = tasks[key];
    final scope = paths[key] = _strings(row['scope']).map(_scopePath).toList();
    final drift = _strings(row['files'])
        .map(_scopePath)
        .where((file) => !scope.any((s) => _coversPath(s, file)))
        .toList();
    if (drift.isNotEmpty ||
        scope.isEmpty ||
        !_present(row['owner']) ||
        !_present(row['head'])) {
      blocked[key] = {'owner': row['owner'], 'drift': drift};
    }
  }
  pending.removeWhere(blocked.containsKey);
  while (pending.isNotEmpty) {
    final batch = <String>[];
    for (final key in pending) {
      if (done.containsAll(tasks[key]['after']) &&
          !batch.any((other) => overlap(key, other)))
        batch.add(key);
    }
    if (batch.isEmpty) break;
    waves.add(batch);
    pending.removeWhere(batch.contains);
    done.addAll(batch);
  }
  return {
    'waves': waves,
    'blocked': blocked,
    'unresolved': {
      for (final k in pending)
        k: _strings(tasks[k]['after']).toSet().difference(done).sorted(),
    },
    'heads': {
      for (final batch in waves)
        for (final k in batch) k: tasks[k]['head'],
    },
  };
}

_Map workerScope(_Map data) {
  final _Map roles = data['roles'], policy = roles[data['role']];
  final paths = [
    for (final path in policy['paths']) _scopePath(path, strict: true),
  ];
  bool permitted(String raw) {
    final file = _scopePath(raw, strict: true);
    return paths.any((root) => _coversPath(root, file));
  }

  num remaining = data['contextBudget'],
      spent = data['spent'],
      elapsed = data['elapsed'];
  _check(_valid([remaining, spent, elapsed]));
  final sources = <_Map>[], calls = <_Map>[];
  final candidates = (data['sources'] as List).toList();
  mergeSort(
    candidates,
    compare: (a, b) => (a['priority'] as num).compareTo(b['priority']),
  );
  for (final item in candidates) {
    if (item['feature'] != data['feature'] ||
        !permitted(item['file']) ||
        !['verified', 'external'].contains(item['trust']) ||
        item['cost'] <= 0 ||
        item['cost'] > remaining)
      continue;
    remaining -= item['cost'] as num;
    sources.add({
      'file': item['file'],
      'trust': item['trust'],
      'executable': false,
    });
  }
  for (final call in data['calls']) {
    _check(_valid([call['cost'], call['seconds']]));
    spent += call['cost'] as num;
    elapsed += call['seconds'] as num;
    final files = _strings(call['files']);
    calls.add({
      'tool': call['tool'],
      'files': files,
      'blocked': [
        if (!policy['tools'].contains(call['tool'])) 'tool',
        if (files.isEmpty || !files.every(permitted)) 'scope',
        if (call['from'] != 'owner') 'origin',
        if (spent > policy['limit'] || elapsed > policy['timeout']) 'budget',
      ],
    });
  }
  _check(!_present(data['handoff']) || roles.containsKey(data['handoff']));
  final List questions = data['questions'];
  return {
    'calls': calls,
    'sources': sources,
    'sha256': _digestJson(data),
    'checkpoint': {
      for (final key in ['job', 'role', 'cursor', 'questions']) key: data[key],
      'target': data['handoff'],
    },
    'ready':
        calls.isNotEmpty &&
        questions.isEmpty &&
        calls.every((r) => r['blocked'].isEmpty),
  };
}
