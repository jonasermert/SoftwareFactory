part of '../../factory_reports.dart';

List _runs(int phase, _Map data) {
  final runs = _rows(data, 'runs');
  switch (phase) {
    case 111:
      final waits = <num>[
        for (final r in runs)
          if (r.containsKey('started') && r['started'] >= r['created'])
            r['started'] - r['created'],
      ]..sort();
      return [
        if (waits.isNotEmpty)
          {
            'count': waits.length,
            'median': _median(waits),
            'p95': waits[(.95 * waits.length).ceil() - 1],
          },
      ];
    case 112:
      final worst = <String, _Map>{};
      for (final r in runs) {
        (r['results'] as Map).forEach((key, v) {
          if (v['end'] == null || v['end'] < v['start']) return;
          final elapsed = v['end'] - v['start'];
          if (!worst.containsKey(key) || elapsed > worst[key]!['seconds'])
            worst[key] = {'step': key, 'run': r['id'], 'seconds': elapsed};
        });
      }
      return worst.values.toList();
    case 113:
      final counts = _counts([
        for (final r in runs)
          if (r.containsKey('ended')) (_day(r['ended']), r['state'] as String),
      ]);
      final keys = counts.keys.toList()
        ..sort(
          (a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1),
        );
      return [
        for (final k in keys) {'day': k.$1, 'state': k.$2, 'count': counts[k]},
      ];
    case 114:
      final items = runs.toList();
      mergeSort(items, compare: (a, b) => a['created'].compareTo(b['created']));
      return [
        for (final r in items)
          if (['waiting', 'blocked'].contains(r['state']))
            {
              'run': r['id'],
              'seconds': max<num>(0, data['now'] - r['created']),
              'state': r['state'],
              'reason': r['reason'] ?? '',
            },
      ];
    case 115:
      final groups = groupBy(runs, (r) => (r['task'], r['version']));
      return groups.entries.map((e) {
        final n = e.value.where((r) => populated(r['parent'])).length;
        return {
          'task': e.key.$1,
          'version': e.key.$2,
          'initial': e.value.length - n,
          'retry': n,
          'percent': _round(100 * n / e.value.length),
        };
      }).toList();
    case 116:
      final children = {
        for (final r in runs)
          if (populated(r['parent'])) r['parent']: r,
      };
      return [
        for (final r in runs)
          if (r['state'] == 'failed' && children.containsKey(r['id']))
            {
              'failure': r['id'],
              'retry': children[r['id']]!['id'],
              'state': children[r['id']]!['state'],
            },
      ];
    case 117:
      final labels = <String>[];
      for (final r in runs.where((r) => r['state'] == 'cancelled')) {
        num? maxTime;
        var last = 'Without confirmation';
        for (final e in (r['results'] as Map).entries) {
          final time = e.value['end'];
          if (time != null && (maxTime == null || time > maxTime)) {
            maxTime = time;
            last = e.key;
          }
        }
        labels.add(last);
      }
      return [
        for (final e in _common(labels)) {'last': e.key, 'count': e.value},
      ];
    case 118:
      final groups = <String, List<num>>{};
      final invalid = [];
      for (final r in runs) {
        if (r.containsKey('started') && r.containsKey('ended')) {
          final elapsed = r['ended'] - r['started'];
          if (elapsed < 0) {
            invalid.add({'invalid': r['id']});
          } else {
            (groups[r['state']] ??= []).add(elapsed);
          }
        }
      }
      return [
        for (final e in groups.entries)
          {'state': e.key, 'median': _median(e.value), 'count': e.value.length},
        ...invalid,
      ];
    case 119:
      final changes = <num, int>{};
      for (final r in runs) {
        if (r.containsKey('started') && (r['ended'] ?? 0) > r['started']) {
          changes[r['started']] = (changes[r['started']] ?? 0) + 1;
          changes[r['ended']] = (changes[r['ended']] ?? 0) - 1;
        }
      }
      var peak = 0, current = 0;
      num? first;
      for (final time in changes.keys.sorted()) {
        current += changes[time]!;
        if (current > peak) {
          peak = current;
          first = time;
        }
      }
      return [
        if (changes.isNotEmpty) {'maximum': peak, 'first': first},
      ];
    default:
      final result = [];
      for (final r in runs) {
        final stamps = <num>[
          for (final k in ['created', 'started', 'ended'])
            if (r.containsKey(k)) r[k],
        ];
        if (!stamps.isSorted())
          result.add({'run': r['id'], 'timestamps': stamps});
      }
      return result;
  }
}
