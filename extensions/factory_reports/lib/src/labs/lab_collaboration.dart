part of '../../lab.dart';

_Map _prOrder(_Map prs) {
  // Match graphlib's insertion order, including dependencies outside this batch.
  final successors = <String, List<String>>{}, counts = <String, int>{};
  for (final e in prs.entries) {
    final [base, _, required] = e.value as List;
    final dependencies = {
      ..._strings(required),
      if (prs.containsKey(base)) base as String,
    }.sorted();
    counts[e.key] = dependencies.length;
    successors.putIfAbsent(e.key, () => []);
    for (final dep in dependencies) {
      counts.putIfAbsent(dep, () => 0);
      (successors[dep] ??= []).add(e.key);
    }
  }
  final queue = Queue.of(counts.keys.where((id) => counts[id] == 0));
  final order = <String>[], seen = <String>{}, shared = <String, List>{};
  while (queue.isNotEmpty) {
    final id = queue.removeFirst();
    order.add(id);
    if (prs.containsKey(id)) {
      final commits = _strings(prs[id][1]);
      shared[id] = seen.intersection(commits.toSet()).sorted();
      seen.addAll(commits);
    }
    for (final child in successors[id]!) {
      final next = counts[child]! - 1;
      counts[child] = next;
      if (next == 0) queue.add(child);
    }
  }
  if (order.length != counts.length) {
    final trace = <String>[], finished = <String>{};
    List<String>? cycle(String id) {
      if (finished.contains(id)) return null;
      final at = trace.indexOf(id);
      if (at >= 0) return [...trace.skip(at), id];
      trace.add(id);
      for (final child in successors[id]!) {
        final loop = cycle(child);
        if (loop != null) return loop;
      }
      trace.removeLast();
      finished.add(id);
      return null;
    }

    for (final id in successors.keys) {
      final loop = cycle(id);
      if (loop != null) return {'cycle': loop};
    }
    throw const FormatException();
  }
  return {
    'order': order,
    'shared': shared,
    'unknown': _diff(order, prs.keys.toList()),
  };
}

_Map _reviewFiles(_Map previous, _Map current) {
  final detailed = current.containsKey('revision') && current['files'] is _Map;
  final _Map files = detailed ? current['files'] : current;
  final result = <String, dynamic>{};
  for (final e in previous.entries) {
    final _Map old = detailed ? e.value['files'] : e.value;
    result[e.key] = {
      'added': _diff(files.keys.toList(), old.keys.toList()),
      'stale': old.keys.where((k) => !_equal.equals(old[k], files[k])).sorted(),
      if (detailed)
        'recheck':
            !_present(current['revision']) ||
            e.value['revision'] != current['revision'],
    };
  }
  return result;
}

dynamic _collaboration(int phase, _Map a) {
  switch (phase) {
    case 431:
      final steps = _strings(a['steps']);
      if (steps.isEmpty || steps.any((v) => v.trim().isEmpty))
        return {
          'complete': false,
          'missing': ['steps'],
        };
      return [
        "${a['platform']} · ${a['device']}",
        for (final (i, s) in steps.indexed) '${i + 1}. $s',
        "Expected: ${a['expected']}",
        ..._strings(a['clean_evidence']),
      ].join('\n');
    case 432:
      Set<String> words(String s) => s
          .toLowerCase()
          .replaceAll('ß', 'ss')
          .replaceAll('ς', 'σ')
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .toSet();
      final original = words(a['title']), signature = a['signature'];
      final scores = <List>[];
      for (final row in a['issues']) {
        final other = words(row[1]);
        if (_present(signature) && _present(row[3]) && row[3] != signature)
          continue;
        final score =
            (_present(signature) && row[3] == signature ? 2 : 0) +
            (row[2] == a['component'] ? 1 : 0) +
            original.intersection(other).length /
                max(1, original.union(other).length);
        if (score != 0) scores.add([row[0], score]);
      }
      mergeSort(scores, compare: (x, y) => y[1].compareTo(x[1]));
      return scores;
    case 433:
      final _Map base = a['base'], local = a['local'], remote = a['remote'];
      final merged = <String, dynamic>{}, conflicts = [];
      final missing = Object();
      for (final key in {
        ...base.keys,
        ...local.keys,
        ...remote.keys,
      }.sorted()) {
        dynamic get(_Map m) => m.containsKey(key) ? m[key] : missing;
        final b = get(base), l = get(local), r = get(remote);
        if (!_equal.equals(l, b) &&
            !_equal.equals(r, b) &&
            !_equal.equals(l, r)) {
          conflicts.add(key);
        } else {
          final value = _equal.equals(l, b) ? r : l;
          if (!identical(value, missing)) merged[key] = value;
        }
      }
      return {'merged': merged, 'conflicts': conflicts};
    case 434:
      final plan = a['planned'], tip = a['tip'];
      return {
        'pending': _diff(a['dependencies'], a['merged']),
        if (plan is _Map) ...{
          'stale': !_present(plan['sha']) || plan['sha'] != tip['sha'],
          'wrongBase': !_present(plan['base']) || plan['base'] != tip['base'],
        } else
          'stale': !_present(plan) || plan != tip,
      };
    case 435:
      final rows = <String>["## Scope\n${a['scope']}"];
      for (final e in const {
        'Screenshots': 'screens',
        'Tests': 'tests',
        'Risks': 'risks',
      }.entries) {
        final values = _present(a[e.value]) ? _strings(a[e.value]) : ['Open'];
        rows.add('## ${e.key}\n${values.map((s) => '- $s').join('\n')}');
      }
      return rows.join('\n\n');
    case 436:
      return _prOrder(a['prs']);
    case 437:
      return _reviewFiles(a['previous'], a['current']);
    case 438:
      if (!_present(a['assigned'])) return 'runner';
      final List steps = a['steps'];
      for (final row in steps) {
        if (['failure', 'cancelled', 'timed_out'].contains(row[1]))
          return row[0];
      }
      return steps.isEmpty ? 'no steps' : 'no recorded failure';
    case 439:
      final out = <String, dynamic>{};
      for (final e in _entries(a['planned'])) {
        final [head, base, checks] =
            (a['current'][e.key] ?? [null, null, {}]) as List;
        out[e.key] = {
          'head': e.value,
          'changed':
              !_present(e.value) || head != e.value || base != a['target'],
          'missing': [
            for (final k in a['required'])
              if (checks[k] != 'success') k,
          ],
        };
      }
      return out;
    case 440:
      final planned = a['planned'], merged = a['merged'];
      final names = planned is _Map ? planned.keys.toList() : planned as List;
      if (planned is _Map) _check(merged is _Map);
      final confirmed = planned is _Map
          ? [
              for (final k in names)
                if (_present(planned[k]) && planned[k] == merged[k]) k,
            ]
          : merged;
      return {
        'unmerged': _diff(names, confirmed),
        'remaining': _intersection(names, a['opened']),
        'drift': [
          for (final e in _entries(a['expected']))
            if (!a['files'].containsKey(e.key) ||
                !_equal.equals(a['files'][e.key], e.value))
              e.key,
        ],
      };
    default:
      throw const FormatException();
  }
}
