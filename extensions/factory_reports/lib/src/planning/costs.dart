part of '../../factory_reports.dart';

const _active = {'running', 'cancelling', 'interrupted', 'leased', 'remote'};
List _costs(int phase, _Map data) {
  final runs = _rows(data, 'runs'), usage = _rows(data, 'usage');
  final _Map limits = data['limits'] ?? {};
  final jobs = {for (final job in runs) job['id']: job};
  final billed = usage.where((r) => r['reserved'] == false);
  final known = billed.where((r) => jobs.containsKey(r['run']));
  num sum(Iterable<_Map> rows, String key) =>
      rows.fold<num>(0, (n, r) => n + (r[key] ?? 0));
  switch (phase) {
    case 151:
      return known.map((r) {
        final predicted = jobs[r['run']]!['checks'].length * 5;
        return {
          'run': r['run'],
          'estimate': predicted,
          'actual': r['seconds'],
          'delta': r['seconds'] - predicted,
        };
      }).toList();
    case 152:
      return [
        for (final r in billed)
          if (r['cents'] == null) {'run': r['run'], 'currency': r['currency']},
      ];
    case 153:
      final active = {
        for (final job in runs)
          if (_active.contains(job['state'])) job['id'],
      };
      return [
        for (final r in usage)
          if (r['reserved'] && !active.contains(r['run']))
            {'run': r['run'], 'seconds': r['seconds']},
      ];
    case 154:
      final items = billed.map((r) => r['run']).toSet();
      return [
        for (final job in runs)
          if (job.containsKey('started') &&
              job.containsKey('ended') &&
              !items.contains(job['id']))
            {'run': job['id'], 'state': job['state']},
      ];
    case 155:
      final times = {'initial': 0 as num, 'retry': 0 as num};
      for (final r in known) {
        final key = populated(jobs[r['run']]!['parent']) ? 'retry' : 'initial';
        times[key] = times[key]! + r['seconds'];
      }
      return [if (known.isNotEmpty) times];
    case 156:
      final totals = groupBy(known, (r) => r['currency']);
      final groups = groupBy(
        known,
        (r) => (r['currency'], jobs[r['run']]!['state']),
      );
      return groups.entries.map((e) {
        final (currency, state) = e.key;
        final currencyRows = totals[currency]!;
        final total = sum(currencyRows, 'cents'), cents = sum(e.value, 'cents');
        return {
          'currency': currency,
          'state': state,
          'cents': cents,
          'unknown': e.value.where((r) => r['cents'] == null).length,
          'share': total != 0 && currencyRows.every((r) => r['cents'] != null)
              ? cents / total
              : null,
        };
      }).toList();
    case 157:
    case 158:
      return limits.entries.map((e) {
        final rows = usage.where((r) => r['currency'] == e.key),
            limit = e.value;
        if (phase == 157)
          return {
            'currency': e.key,
            'remaining': {
              for (final k in ['seconds', 'cents'])
                k: rows.every((r) => r[k] != null)
                    ? (limit[k] * limit['warning'] / 100).ceil() - sum(rows, k)
                    : null,
            },
          };
        final samples = rows
            .where((r) => !r['reserved'] && r['seconds'] > 0)
            .map((r) => r['seconds']);
        final typical = samples.isEmpty ? null : _median(samples);
        final left = max<num>(0, limit['seconds'] - sum(rows, 'seconds'));
        return {
          'currency': e.key,
          'n': samples.length,
          'median': typical,
          'runs': typical == null ? null : left ~/ typical,
        };
      }).toList();
    case 159:
      final totals = <(dynamic, dynamic, dynamic), _Map>{};
      for (final r in usage) {
        final job = jobs[r['run']];
        if (job == null) continue;
        final row = totals[(job['task'], job['version'], r['currency'])] ??= {};
        final key = r['reserved'] ? 'reserved' : 'billed';
        row[key] = (row[key] ?? 0) + (r['cents'] ?? 0);
        row['unknown'] = (row['unknown'] ?? 0) + (r['cents'] == null ? 1 : 0);
      }
      return [
        for (final e in totals.entries)
          {
            'task': e.key.$1,
            'version': e.key.$2,
            'currency': e.key.$3,
            ...e.value,
          },
      ];
    default:
      final booked = usage.map((r) => r['run']).toSet();
      final waiting = runs.where(
        (j) =>
            ['waiting', 'blocked'].contains(j['state']) &&
            !booked.contains(j['id']),
      );
      if (waiting.isEmpty) return [];
      final seconds = waiting.map((j) => 5 * (j['checks'] as List).length).sum;
      final limit = limits['EUR'];
      final available = limit == null
          ? null
          : limit['seconds'] -
                sum(usage.where((r) => r['currency'] == 'EUR'), 'seconds');
      return [
        {
          'waiting': waiting.length,
          'required': seconds,
          'available': available,
          'overrun': available == null
              ? null
              : max<num>(0, seconds - available),
        },
      ];
  }
}
