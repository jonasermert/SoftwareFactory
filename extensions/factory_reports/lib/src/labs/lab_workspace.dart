part of '../../lab.dart';

_Map packageChanges(_Map before, _Map after) => {
  for (final k in {...before.keys, ...after.keys}.sorted())
    if (!before.containsKey(k) ||
        !after.containsKey(k) ||
        !_equal.equals(before[k], after[k]))
      k: !before.containsKey(k)
          ? 'added'
          : !after.containsKey(k)
          ? 'removed'
          : 'modified',
};
dynamic _trace(_Map deps, dynamic root, String target) {
  if (root is List)
    return {for (final member in root) member: _trace(deps, member, target)};
  final queue = Queue<List<String>>()..add([root]), seen = <String>{root};
  while (queue.isNotEmpty) {
    final route = queue.removeFirst();
    if (route.last == target) return route;
    for (final name in deps[route.last] ?? []) {
      if (seen.add(name)) queue.add([...route, name]);
    }
  }
  return [];
}

dynamic _packageUpgrade(dynamic name, dynamic changes, _Map deps, _Map tests) {
  final reverse = <String, List<String>>{};
  for (final e in deps.entries) {
    for (final v in _strings(e.value).toSet()) {
      (reverse[v] ??= []).add(e.key);
    }
  }
  _Map impacted(String key, bool includeSelf) {
    final pending = Queue<String>()..add(key);
    final seen = <String>{key};
    while (pending.isNotEmpty) {
      for (final owner in reverse[pending.removeFirst()] ?? <String>[]) {
        if (seen.add(owner)) pending.add(owner);
      }
    }
    return {
      for (final owner in deps.keys)
        if ((includeSelf || owner != key) && seen.contains(owner))
          owner: tests[owner] ?? [],
    };
  }

  if (name is! List)
    return {'changes': changes, 'affected': impacted(name, true)};
  final rows = [
    for (final p in name)
      <String, dynamic>{
        'package': p,
        'affected': impacted(p, false),
        'direct': reverse[p]?.length ?? 0,
      },
  ];
  rows.sort((a, b) {
    final int byUsers = b['affected'].length.compareTo(a['affected'].length);
    if (byUsers != 0) return byUsers;
    return a['direct'] == b['direct']
        ? a['package'].compareTo(b['package'])
        : b['direct'].compareTo(a['direct']);
  });
  return rows;
}

dynamic _workspace(int phase, _Map a) {
  switch (phase) {
    case 371:
      final paths = _strings(a['paths']), cli = _strings(a['cli']);
      for (final name in [...paths, ...cli]) {
        _check(
          name.trim().isNotEmpty &&
              p.windows.rootPrefix(name).isEmpty &&
              !RegExp(r'^[a-zA-Z]:').hasMatch(name) &&
              !name.split(RegExp(r'[/\\]')).contains('..'),
        );
      }
      return {
        'unmatched': _ordered([..._diff(paths, cli), ..._diff(cli, paths)]),
        'invalid': [
          for (final path in paths)
            if (a['resolution'][path] != 'workspace') path,
        ],
      };
    case 372:
      final out = <String, Map<String, List<String>>>{};
      for (final e in _entries(a['members'])) {
        for (final dep in _entries(e.value)) {
          ((out[dep.key] ??= {})[dep.value] ??= []).add(e.key);
        }
      }
      return out;
    case 373:
      return _trace(a['deps'], a['root'], a['target']);
    case 374:
      final today = _date(a['day']);
      final _Map records = a['records'];
      return [
        for (final key in a['active'])
          if (!records.containsKey(key) ||
              records[key].length != 3 ||
              _strings(records[key]).any((s) => s.trim().isEmpty) ||
              _date(records[key][1]).isBefore(today))
            key,
      ];
    case 375:
      return _packageUpgrade(a['package'], a['changes'], a['deps'], a['tests']);
    case 376:
      final names = _strings(a['packages']);
      _check(names.toSet().length == names.length);
      final sets = [
        for (final name in names) {name},
      ];
      for (final edge in a['links']) {
        _check(
          edge.length == 2 &&
              names.contains(edge[0]) &&
              names.contains(edge[1]),
        );
        final selected = sets
            .where((s) => s.contains(edge[0]) || s.contains(edge[1]))
            .toList();
        if (selected.length == 2) {
          sets.remove(selected.last);
          selected.first.addAll(selected.last);
        }
      }
      return [for (final group in sets) group.sorted()];
    case 377:
      return {
        'missed': [
          for (final e in _entries(a['constraints']))
            if (a['resolved'][e.key] != e.value) e.key,
        ],
        'tests': a['test_exit'] == 0,
      };
    case 378:
      return packageChanges(a['before'], a['after']);
    case 379:
      var provider = a['provider'];
      if (provider is _Map) {
        if (provider['approved'] != true)
          return [
            for (final name in a['consumers'])
              {'package': name, 'blockedBy': provider['name']},
          ];
        provider = provider['name'];
      }
      return [
        for (final name in [provider, ...a['consumers']])
          {
            'package': name,
            'requires': name == provider ? [] : [provider],
            'upgrade': a['new'],
            'rollback': a['old'],
          },
      ];
    case 380:
      final diff = packageChanges(a['old'], a['new']);
      final group = _strings(a['group']);
      _Map tests = a['tests'];
      if (tests['resolved'] is _Map) {
        if (!_equal.equals(tests['resolved'], a['new']))
          return {'diff': diff, 'missing': group.sorted()};
        tests = tests['passed'];
      }
      return {
        'diff': diff,
        'missing': [
          for (final name in group)
            if (!a['new'].containsKey(name) || tests[name] != true) name,
        ],
      };
    default:
      throw const FormatException();
  }
}
