part of '../../lab.dart';

bool _valid(Iterable values) =>
    values.every((v) => v is num && v.isFinite && v >= 0);
num _middle(Iterable<num> values) {
  final sorted = values.sorted();
  final pos = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[pos]
      : (sorted[pos - 1] + sorted[pos]) / 2;
}

_Map _outliers(dynamic values) {
  if (values is _Map) {
    final List rows = values['samples'];
    final reasons = <String, String>{};
    final accepted = <num>[];
    for (final (i, row) in rows.indexed) {
      _check(_valid([row['value']]));
      if (row.containsKey('exclude')) {
        final String reason = row['exclude'].trim();
        _check(reason.isNotEmpty);
        reasons['$i'] = reason;
      } else {
        accepted.add(row['value']);
      }
    }
    return {'raw': rows, 'exclusions': reasons, 'summary': _outliers(accepted)};
  }
  final data = (values as List).cast<num>();
  _check(data.isNotEmpty && _valid(data));
  final center = _middle(data);
  final mad = _middle(data.map((x) => (x - center).abs()));
  return {
    'raw': values,
    'median': center,
    'outliers': data.where((x) => (x - center).abs() > 3 * mad).toList(),
    'p95': data.sorted()[(data.length * .95).ceil() - 1],
  };
}

_Map _labBudget(_Map limits, _Map values) {
  if (limits.containsKey('thresholds')) {
    for (final k in ['device', 'journey', 'revision']) {
      _check(
        limits[k] != null &&
            limits[k] != '' &&
            limits[k] != false &&
            limits[k] != 0 &&
            _equal.equals(limits[k], values[k]),
      );
    }
    final _Map thresholds = limits['thresholds'];
    _check(
      _equal.equals(thresholds.keys.toSet(), {'startMs', 'frameMs', 'bytes'}),
    );
    final report = _labBudget(thresholds, values['measured']);
    return {
      ...report,
      'passed': report['missing'].isEmpty && report['over'].isEmpty,
      'profile': orderHash(limits),
    };
  }
  _check(limits.isNotEmpty && _valid([...limits.values, ...values.values]));
  return {
    'over': [
      for (final e in limits.entries)
        if (values.containsKey(e.key) && values[e.key] > e.value) e.key,
    ],
    'missing': limits.keys.whereNot(values.containsKey).sorted(),
  };
}

dynamic _performance(int phase, _Map a) {
  switch (phase) {
    case 321:
      final List events = a['events'];
      final invalid = <int>[], accepted = <_Map>[];
      for (final (i, e) in events.indexed) {
        if (e is _Map && _valid([e['ts'], e['dur']])) {
          accepted.add(e);
        } else {
          invalid.add(i);
        }
      }
      mergeSort(accepted, compare: (x, y) => x['ts'].compareTo(y['ts']));
      return {'invalid': invalid, 'events': accepted};
    case 322:
      final num ui = a['ui'], raster = a['raster'];
      final List rates = a['hz'];
      _check(_valid([ui, raster, ...rates]) && !rates.contains(0));
      return [
        for (final h in rates)
          {
            'hz': h,
            'slow': ui >= raster ? 'ui' : 'raster',
            'over': max(ui, raster) > 1000 / h,
          },
      ];
    case 323:
      return [
        for (final r in a['frames'])
          if (r[1] > a['budget']) [r[0], r[1] - a['budget']],
      ];
    case 324:
      final num start = a['start'], first = a['first'], ready = a['ready'];
      _check(_valid([start, first, ready]) && start <= first && first <= ready);
      return {
        'first': first - start,
        'interactive': ready - first,
        'total': ready - start,
      };
    case 325:
      final int warmup = a['warmup'];
      final List data = a['bytesUsed'];
      _check(warmup >= 0 && warmup <= data.length - 2 && _valid(data));
      final v = data.sublist(warmup);
      return {
        'growth': v.last - v.first,
        'sustained':
            v.length >= 3 && v.indexed.skip(1).every((e) => e.$2 > v[e.$1 - 1]),
      };
    case 326:
      return [
        for (final r in a['images'])
          if (r[1] * r[2] > r[3] * r[4])
            {'name': r[0], 'extraBytes': 4 * (r[1] * r[2] - r[3] * r[4])},
      ];
    case 327:
      final List main = a['main'], worker = a['worker'];
      _check(_valid([main[0], worker[0], a['transfer']]));
      final same = _equal.equals(main[1], worker[1]);
      return {
        'same': same,
        'saved': same ? main[0] - worker[0] - a['transfer'] : null,
      };
    case 328:
      final _Map baseline = a['baseline'], candidate = a['candidate'];
      _check(_valid([baseline['mWh'], candidate['mWh']]));
      if (['brightness', 'net', 'scenario'].any(
            (k) =>
                baseline[k] == null ||
                !_equal.equals(baseline[k], candidate[k]),
          ) ||
          baseline['device'] != candidate['device'])
        return null;
      return candidate['mWh'] - baseline['mWh'];
    case 329:
      return _outliers(a['values']);
    case 330:
      return _labBudget(a['limits'], a['values']);
    default:
      throw const FormatException();
  }
}
