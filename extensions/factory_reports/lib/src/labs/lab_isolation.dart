part of '../../lab.dart';

List<String> evidenceDifferences(
  Map<String, dynamic> expected,
  Map<String, dynamic> actual,
) => {...expected.keys, ...actual.keys}
    .where(
      (k) =>
          !actual.containsKey(k) ||
          !_present(expected[k]) ||
          !_equal.equals(expected[k], actual[k]),
    )
    .sorted();
dynamic _overlap(_Map changes) {
  if (changes.isNotEmpty && changes.values.every((v) => v is _Map)) {
    final lines = <(String, int), List<String>>{};
    for (final e in changes.entries) {
      for (final file in _entries(e.value)) {
        for (final n in (file.value as List).cast<int>().toSet()) {
          _check(n > 0);
          (lines[(file.key, n)] ??= []).add(e.key);
        }
      }
    }
    final keys = lines.keys.sorted(
      (a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1),
    );
    return [
      for (final key in keys)
        if (lines[key]!.length > 1)
          {'path': key.$1, 'line': key.$2, 'tasks': lines[key]!.sorted()},
    ];
  }
  final owners = <String, List<String>>{};
  for (final e in changes.entries) {
    for (final path in _strings(e.value).toSet()) {
      (owners[path] ??= []).add(e.key);
    }
  }
  return owners..removeWhere((k, v) => v.length <= 1);
}

dynamic _isolation(int phase, _Map a) {
  switch (phase) {
    case 421:
      return RegExp(r'^[a-f0-9]{40}$').hasMatch(a['commit']) &&
          a['approved'].contains(a['commit']);
    case 422:
      final _Map available = a['available'];
      return [
        for (final e in _entries(a['required']))
          if (!available.containsKey(e.key) ||
              available[e.key].runtimeType != e.value.runtimeType ||
              !_equal.equals(available[e.key], e.value))
            e.key,
      ];
    case 423:
      var project = a['project'];
      if (project is _Map) {
        _check(_equal.equals(project['mounts'], ['/work']));
        project = project['name'];
      }
      _check(
        RegExp(r'^[a-z0-9][a-z0-9./_-]*@sha256:[a-f0-9]{64}$')
                .hasMatch(a['image']) &&
            RegExp(r'^[a-z][a-z0-9_-]*$').hasMatch(project),
      );
      return [
        '--network=none',
        '--read-only',
        '--mount',
        'type=volume,src=$project,dst=/work',
        a['image'],
      ];
    case 424:
      final num cpu = a['cpu'];
      final int memory = a['memory_mb'], seconds = a['seconds'];
      _check(
        cpu > 0 &&
            cpu <= 64 &&
            memory >= 128 &&
            memory <= 65536 &&
            seconds >= 1 &&
            seconds <= 86400,
      );
      return {
        'timeout': seconds,
        'args': [
          '--cpus=$cpu',
          '--memory=${memory}m',
          '--memory-swap=${memory}m',
        ],
      };
    case 425:
      final allowed = _strings(a['allowed']).toSet();
      final decisions = <String, String>{};
      for (final e in _entries(a['steps'])) {
        final hosts = _strings(e.value);
        _check(hosts.every((s) => s.trim().isNotEmpty));
        decisions[e.key] = hosts.isEmpty
            ? 'offline'
            : allowed.containsAll(hosts)
            ? 'declared'
            : 'blocked';
      }
      return decisions;
    case 426:
      _check(['sdk', 'lock', 'platform'].every((k) => _present(a[k])));
      return _digestJson([a['sdk'], a['lock'], a['platform'], a['flags']]);
    case 427:
      return evidenceDifferences(a['expected'], a['actual']);
    case 428:
      return _overlap(a['changes']);
    case 429:
      return [
        for (final r in a['folders'])
          if (!a['assigned'].contains(r[0]))
            {'path': r[0], 'owner': r[1], 'dirty': r[2]},
      ];
    case 430:
      final _Map spec = a['spec'], actual = a['actual'];
      final independent =
          _present(a['source']) &&
          _present(a['runner']) &&
          a['source'] != a['runner'];
      return {
        'independent': independent,
        if (spec.containsKey('tools') && spec.containsKey('tests')) ...{
          'tools': evidenceDifferences(spec['tools'], actual['tools'] ?? {}),
          'tests': evidenceDifferences(spec['tests'], actual['tests'] ?? {}),
        } else
          'differences': evidenceDifferences(spec, actual),
      };
    default:
      throw const FormatException();
  }
}
