part of '../../lab.dart';

_Map _compatibility(dynamic required, _Map backend) {
  if (required is _Map) {
    _check(
      RegExp(r'^[0-9a-f]{40}$').hasMatch(required['commit']) &&
          backend.isNotEmpty,
    );
    final missing = _compatibility(required['operations'], backend);
    return {
      'commit': required['commit'],
      'missing': missing,
      'blocked': missing.keys.where((k) => missing[k].isNotEmpty).sorted(),
    };
  }
  return {for (final e in backend.entries) e.key: _diff(required, e.value)};
}

dynamic _api(int phase, _Map a) {
  switch (phase) {
    case 291:
      return _openApi(a['spec']);
    case 292:
      final _Map before = a['old'], after = a['new'];
      final _Map x = before['operations'] ?? {}, y = after['operations'] ?? {};
      return {
        'required': _diff(after['required'], before['required']),
        'removed': _diff(before['codes'], after['codes']),
        if (before.containsKey('operations') ||
            after.containsKey('operations')) ...{
          'removedOperations': _diff(x.keys.toList(), y.keys.toList()),
          'changedResponses': x.keys
              .where((k) => y.containsKey(k) && !_equal.equals(x[k], y[k]))
              .sorted(),
        },
      };
    case 293:
      final _Map record = a['record'];
      return {
        'missing': _diff(a['required'], record.keys.toList()),
        'unknown': [
          for (final e in _entries(a['enums']))
            if (record.containsKey(e.key) && !e.value.contains(record[e.key]))
              e.key,
        ],
      };
    case 294:
      return [
        for (final path in a['requests'])
          if (a['routes'].containsKey(path)) a['routes'][path] else [404, null],
      ];
    case 295:
      final counts = <String, int>{};
      return [
        for (final path in a['requests'])
          a['faults'][path]?['${counts.update(path, (n) => n + 1, ifAbsent: () => 1)}'] ??
              200,
      ];
    case 296:
      return <dynamic>{for (final page in a['pages']) ...page}.toList();
    case 297:
      final latest = a['latest'];
      if (latest is _Map) {
        final out = {'stale': [], 'cancelled': [], 'accepted': []};
        for (final row in a['responses']) {
          final status = a['cancelled'].contains(row[0])
              ? 'cancelled'
              : row[0] != latest['id']
              ? 'stale'
              : 'accepted';
          out[status]!.add(row[status == 'accepted' ? 1 : 0]);
        }
        return out;
      }
      return [
        for (final r in a['responses'])
          if (r[0] == latest && !a['cancelled'].contains(r[0])) r[1],
      ];
    case 298:
      final _Map x = a['previous'], y = a['output'];
      return {
        'input': _digestJson([a['schema'], a['version']]),
        'changed': {...x.keys, ...y.keys}
            .where(
              (k) =>
                  !x.containsKey(k) ||
                  !y.containsKey(k) ||
                  !_equal.equals(x[k], y[k]),
            )
            .sorted(),
      };
    case 299:
      return _compatibility(a['required'], a['backend']);
    case 300:
      final out = <String>[];
      var attempt = 0;
      for (final status in a['responses']) {
        if (status >= 500 && attempt < a['retries']) {
          out.add('retry');
          attempt++;
        } else {
          out.add(status >= 200 && status < 300 ? 'success' : 'error');
          attempt = 0;
        }
      }
      return out;
    default:
      throw const FormatException();
  }
}
