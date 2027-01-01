part of '../../lab.dart';

DateTime _date(String text) {
  final parts = RegExp(r'^(\d{4})-?(\d\d)-?(\d\d)$').firstMatch(text)!;
  final y = int.parse(parts[1]!),
      m = int.parse(parts[2]!),
      d = int.parse(parts[3]!);
  final stamp = DateTime.utc(y, m, d);
  _check(stamp.year == y && y > 0 && stamp.month == m && stamp.day == d);
  return stamp;
}

String _plusDays(DateTime stamp, int days) {
  _check(days.abs() <= 3660000);
  final end = stamp.add(Duration(days: days));
  _check(end.year >= 1 && end.year <= 9999);
  return end.toIso8601String().substring(0, 10);
}

List _sampleIds(int seed, int rows) {
  _check(rows > 0 && rows <= 512);
  final rng = _FixtureRandom(seed);
  // For these bounds the legacy sample always used rejection sampling.
  final picked = <int>{};
  while (picked.length < rows) {
    picked.add(rng.below(10000));
  }
  return picked.toList();
}

dynamic _calibrate(dynamic runs) {
  if (runs is! _Map)
    return _ordered([
      for (final row in runs) ..._diff(row['failed'], row['selected']),
    ]);
  final List history = runs['history'];
  final forced = <String>{}, misses = <String, List>{}, seen = <String>{};
  _check(history.isNotEmpty && runs['project'].isNotEmpty);
  for (final row in history) {
    _check(
      row['project'] == runs['project'] &&
          row['commit'].isNotEmpty &&
          seen.add(row['commit']) &&
          row['complete'] == true,
    );
    final missing = _diff(row['failed'], row['selected']);
    if (missing.isNotEmpty) {
      misses[row['commit']] = missing;
      final paths = _strings(row['changed']);
      forced.addAll(paths.isEmpty ? ['*'] : paths);
    }
  }
  final full =
      forced.contains('*') || _strings(runs['changed']).any(forced.contains);
  return {
    'misses': misses,
    'forceFullFor': forced.sorted(),
    'full': full,
    'selected': _ordered(runs[full ? 'allTests' : 'selected']),
  };
}

dynamic _strategy(int phase, _Map a) {
  switch (phase) {
    case 301:
      final identities = <String>{};
      for (final value in a['tests']) {
        final tuple = value is _Map
            ? [
                for (final k in ['package', 'file', 'type', 'group', 'name'])
                  value[k],
              ]
            : _strings(value);
        _check(
          tuple.length >= 3 &&
              tuple.every(
                (s) => s is String && s.trim().isNotEmpty && !s.contains('::'),
              ) &&
              identities.add(tuple.join('::')),
        );
      }
      return identities.toList();
    case 302:
      return _affected(a['files'], a['imports'], a['tests']);
    case 303:
      final tests = _strings(a['allTests']).toSet();
      _check(tests.containsAll(_strings(a['selected'])));
      final patterns = _strings(a['patterns']);
      return _strings(a['changes']).any(
            (item) => patterns.any(
              (pat) => _wildcard(item.replaceAll('\\', '/'), pat),
            ),
          )
          ? a['allTests']
          : a['selected'];
    case 304:
      final seed = a['seed'];
      if (seed is! _Map) return _sampleIds(seed, a['rows']);
      final date = _date(seed['start']),
          ids = _sampleIds(seed['value'], a['rows']),
          rng = _FixtureRandom(seed['value']);
      return [
        for (final (i, key) in ids.indexed)
          {
            'id': key,
            'date': _plusDays(date, i),
            'parent': i == 0 ? null : ids[rng.below(i)],
          },
      ];
    case 305:
      final start = a['start'];
      if (start is! _Map) return _plusDays(_date(start), a['days']);
      final int days = a['days'];
      _zoneTime(start['instant'], start['zone']);
      _check(days.abs() <= 3660000);
      final stamp = DateTime.parse(start['instant']).add(Duration(days: days));
      _check(stamp.year > 0 && stamp.year <= 9999);
      return _zoneTime(stamp.toIso8601String(), start['zone']);
    case 306:
      final order = List.of(a['tests'] as List),
          rng = _FixtureRandom(a['seed']);
      for (var i = order.length - 1; i > 0; i--) {
        final j = rng.below(i + 1);
        final temp = order[i];
        order[i] = order[j];
        order[j] = temp;
      }
      return {
        'seed': a['seed'],
        'order': order,
        'reverse': order.reversed.toList(),
      };
    case 307:
      final slots = <List<String>>[], resources = <Set<String>>[];
      for (final e in _entries(a['requests'])) {
        final needs = _strings(e.value);
        _check(needs.every((item) => item.trim().isNotEmpty));
        var index = resources.indexWhere((s) => !needs.any(s.contains));
        if (index < 0) {
          index = slots.length;
          slots.add([]);
          resources.add({});
        }
        slots[index].add(e.key);
        resources[index].addAll(needs);
      }
      return slots;
    case 308:
      final int count = a['count'];
      final _Map times = a['times'];
      _check(count > 0 && count <= 64 && _valid(times.values));
      final bins = [
        for (var i = 0; i < count; i++)
          <String, dynamic>{'seconds': 0, 'tests': []},
      ];
      for (final name in times.keys.sorted(
        (x, y) => times[x] == times[y]
            ? x.compareTo(y)
            : times[y].compareTo(times[x]),
      )) {
        final bin = bins.reduce(
          (x, y) =>
              y['seconds'] < x['seconds'] ||
                  y['seconds'] == x['seconds'] &&
                      y['tests'].length < x['tests'].length
              ? y
              : x,
        );
        bin['seconds'] += times[name];
        bin['tests'].add(name);
      }
      return bins;
    case 309:
      final out = [];
      for (final (i, line) in _strings(a['lines']).indexed) {
        for (final e in const {
          ' == ': ' != ',
          ' > ': ' <= ',
          ' < ': ' >= ',
        }.entries) {
          if (line.contains(e.key)) {
            out.add({
              'line': i + 1,
              'mutant': line.replaceFirst(e.key, e.value),
              'survived': !a['killed'].contains(i + 1),
            });
            break;
          }
        }
      }
      return out;
    case 310:
      return _calibrate(a['runs']);
    default:
      throw const FormatException();
  }
}
