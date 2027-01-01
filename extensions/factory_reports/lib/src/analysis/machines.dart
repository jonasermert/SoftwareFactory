part of '../../factory_reports.dart';

List _machines(int phase, _Map data) {
  final nodes = _rows(data, 'nodes'), runs = _rows(data, 'runs');
  final _Map pairs = data['pairs'] ?? {};
  final now = data['now'];
  bool usable(_Map n) =>
      n['state'] == 'active' &&
      n['verified'] &&
      now >= n['seen'] &&
      now - n['seen'] < 300 &&
      pairs[n['id']] == 'connected';
  switch (phase) {
    case 161:
      final result = <_Map>[];
      for (final n in nodes.where((n) => n['state'] == 'active')) {
        final age = populated(n['seen']) ? now - n['seen'] : null;
        result.add({
          'node': n['id'],
          'age': age,
          'status': age == null
              ? 'unknown'
              : age >= 0 && age < 300
              ? 'fresh'
              : 'stale',
        });
      }
      mergeSort(
        result,
        compare: (a, b) => (b['age'] ?? -1).compareTo(a['age'] ?? -1),
      );
      return result;
    case 162:
    case 163:
      final groups = groupBy(nodes.where(usable), (n) => (n['os'], n['arch']));
      if (phase == 162)
        return [
          for (final e in groups.entries)
            {
              'os': e.key.$1,
              'arch': e.key.$2,
              'free': e.value.map((v) => v['free'] as int).sum,
            },
        ];
      return [
        for (final e in groups.entries)
          if (e.value.map((v) => v['id']).toSet().length == 1)
            {
              'platform': [e.key.$1, e.key.$2],
              'only': e.value.first['id'],
            },
      ];
    case 164:
      final matrix = _counts([
        for (final n in nodes)
          if (n['state'] != 'removed')
            for (final sdk in ['git', 'python', 'dart', 'flutter'])
              (n['os'], sdk, n['sdks'][sdk] ?? 'missing'),
      ]);
      final keys = matrix.keys.toList()
        ..sort((a, b) => _cmp([a.$1, a.$2, a.$3], [b.$1, b.$2, b.$3]));
      return [
        for (final k in keys)
          {'system': k.$1, 'sdk': k.$2, 'version': k.$3, 'count': matrix[k]},
      ];
    case 165:
      return [
        for (final j in runs)
          if (['waiting', 'blocked'].contains(j['state']) &&
              !nodes.any(
                (n) =>
                    usable(n) &&
                    (n['actions'] as List).toSet().containsAll(j['checks']) &&
                    ((j['target'] ?? {}) as Map).entries.every(
                      (e) => n[e.key] == e.value,
                    ),
              ))
            {'run': j['id'], 'required': j['checks']},
      ];
    case 166:
      final used = _counts([
        for (final j in runs)
          if (_active.contains(j['state'])) j['node'],
      ]);
      return [
        for (final n in nodes)
          if (n['free'] + (used[n['id']] ?? 0) != n['slots'])
            {
              'node': n['id'],
              'declared': n['free'],
              'expected': n['slots'] - (used[n['id']] ?? 0),
            },
      ];
    case 167:
      final result = <_Map>[
        for (final r in runs)
          if (populated(r['node']) &&
              ['leased', 'remote', 'interrupted'].contains(r['state']))
            {
              'run': r['id'],
              'node': r['node'],
              'seconds': r['until'] - now,
              'started': r.containsKey('started'),
              'state': r['state'],
            },
      ];
      mergeSort(
        result,
        compare: (a, b) => a['seconds'].compareTo(b['seconds']),
      );
      return result;
    case 168:
      return [
        for (final r in runs)
          if (populated(r['node']) &&
              _active.contains(r['state']) &&
              pairs[r['node']] != 'connected')
            {
              'run': r['id'],
              'node': r['node'],
              'binding': pairs.containsKey(r['node'])
                  ? pairs[r['node']]
                  : 'missing',
            },
      ];
    case 169:
      return [
        for (final r in runs)
          if (populated(r['node']) &&
              r.containsKey('ended') &&
              r['clean'] != true)
            {'run': r['id'], 'node': r['node'], 'state': r['state']},
      ];
    default:
      final groups = groupBy(runs.where((r) => r['state'] == 'interrupted'), (
        r,
      ) {
        final late = r['late'] ?? {};
        return late.containsKey('report')
            ? 'Result'
            : late.containsKey('stop')
            ? 'Standstill'
            : 'Unclear';
      });
      return [
        for (final e in groups.entries)
          {
            'proof': e.key,
            'runs': e.value.map((v) => v['id']).toList()..sort(),
            'count': e.value.length,
          },
      ];
  }
}
