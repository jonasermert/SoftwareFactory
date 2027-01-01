part of '../../lab.dart';

num _capacity(dynamic spans, num load) {
  List windows = spans is _Map ? spans['available'] : spans;
  if (spans is _Map) {
    for (final [num left, num right] in spans['absent'] as List) {
      _check(left <= right);
      windows = [
        for (final [num a, num b] in windows) ...[
          if (min(b, left) > a) [a, min(b, left)],
          if (b > max(a, right)) [max(a, right), b],
        ],
      ];
    }
  }
  num total = 0, end = 0;
  for (final [num start, num stop] in windows.sorted(_byRow)) {
    total += max(0, stop - max(start, end));
    end = max(end, stop);
  }
  return total - load;
}

_Map _critical(_Map tasks, num deadline) {
  final graph = <String, List<String>>{},
      successors = <String, List<String>>{},
      degree = <String, int>{};
  for (final e in tasks.entries) {
    final deps = _strings(e.value[1]);
    graph[e.key] = deps;
    degree[e.key] = deps.length;
    for (final dep in deps) {
      _check(tasks.containsKey(dep));
      degree.putIfAbsent(dep, () => 0);
      (successors[dep] ??= []).add(e.key);
    }
  }
  final pending = Queue.of(degree.keys.where((id) => degree[id] == 0));
  final end = <String, num>{}, parent = <String, String?>{};
  String longest(String a, String b) => end[a]! >= end[b]! ? a : b;
  while (pending.isNotEmpty) {
    final id = pending.removeFirst();
    final deps = graph[id]!;
    final prev = deps.isEmpty ? null : deps.reduce(longest);
    parent[id] = prev;
    end[id] = (end[prev] ?? 0) + (tasks[id][0] as num);
    for (final child in successors[id] ?? <String>[]) {
      degree[child] = degree[child]! - 1;
      if (degree[child] == 0) pending.add(child);
    }
  }
  _check(end.isNotEmpty && tasks.length == end.length);
  String? node = end.keys.reduce(longest);
  final finish = end[node]!, route = <String>[];
  while (node != null) {
    route.add(node);
    node = parent[node];
  }
  return {
    'path': route.reversed.toList(),
    'finish': finish,
    'buffer': deadline - finish,
  };
}

_Map _allocation(dynamic minutes, _Map weights) {
  if (minutes is _Map) {
    final data = _allocation(minutes['total'], weights);
    final _Map rates = minutes['rates'];
    return {
      for (final e in data.entries)
        e.key: {
          'minutes': e.value,
          'cost': rates[e.key] == null ? null : e.value * rates[e.key],
        },
    };
  }
  final total = weights.values.cast<num>().sum;
  _check(total > 0 && minutes >= 0 && _valid(weights.values));
  return weights.map((k, v) => MapEntry(k, minutes * v / total));
}

dynamic _portfolio(int phase, _Map a) {
  switch (phase) {
    case 471:
      final out = <String, _Map>{};
      for (final e in _entries(a['products'])) {
        for (final item in _strings(e.value).toSet()) {
          (out[item] ??= {
            'kind': a['types'][item],
            'products': [],
          })['products'].add(e.key);
        }
      }
      return out;
    case 472:
      _Map roles = a['roles'];
      if (roles.containsKey('as_of')) {
        final day = _date(roles['as_of']);
        roles = {
          for (final e in _entries(roles['members']))
            e.key: [
              for (final person in e.value)
                if (person['enabled'] == true &&
                    (!_present(person['until']) ||
                        !_date(person['until']).isBefore(day)))
                  person['name'],
            ],
        };
      }
      return [
        for (final key in ['android', 'apple', 'web', 'desktop'])
          if ((roles[key] ?? []).where(_present).toSet().length < 2) key,
      ];
    case 473:
      return {
        for (final e in _entries(a['windows']))
          e.key: _capacity(e.value, a['load'][e.key] ?? 0),
      };
    case 474:
      final _Map dates = a['dates'];
      return {
        for (final e in dates.entries)
          e.key: {
            'due': e.value,
            'criteria': a['criteria'],
            'late': [
              for (final dep in a['dependencies'][e.key] ?? [])
                if (!dates.containsKey(dep) ||
                    dates[dep].compareTo(e.value) > 0)
                  dep,
            ],
          },
      };
    case 475:
      return _critical(a['tasks'], a['deadline']);
    case 476:
      final int count = a['runners'];
      _check(count > 0 && count <= 512);
      final loads = List<num>.filled(count, 0);
      for (final duration
          in (a['jobs'] as List).cast<num>().sorted().reversed) {
        loads[loads.indexOf(loads.min)] += duration;
      }
      return {'loads': loads, 'buffer': a['deadline'] - loads.max};
    case 477:
      return _allocation(a['minutes'], a['weights']);
    case 478:
      var person = a['person'];
      if (person is _Map) {
        if (person['enabled'] != true) return [];
        person = person['name'];
      }
      return [
        for (final r in a['items'])
          if (r[0] == person) {'kind': r[1], 'project': r[2]},
      ];
    case 479:
      final allowed = {
        for (final e in _entries(a['projects']))
          if (a['allowed'].contains(e.key)) e.key: e.value,
      };
      return {
        'projects': allowed,
        'runs': allowed.values.map<num>((row) => row['runs']).sum,
      };
    case 480:
      final List rows = a['rows'];
      final detailed = rows.any((v) => v.containsKey('metrics'));
      return [
        for (final row in rows)
          {
            for (final k in ['goal', 'result', 'risk', 'decision'])
              if (row[k] is String) k: row[k],
            if (detailed)
              'metrics': [
                for (final item in row['metrics'] ?? [])
                  if (item['approved'] == true && _present(item['proof']))
                    {'value': item['value'], 'proof': item['proof']},
              ],
          },
      ];
    default:
      throw const FormatException();
  }
}
