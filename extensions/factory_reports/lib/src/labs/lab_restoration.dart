part of '../../lab.dart';

String _fold(dynamic v) => v == null
    ? 'none'
    : v
          .toString()
          .trim()
          .toLowerCase()
          .replaceAll('ß', 'ss')
          .replaceAll('ς', 'σ');
_Map _setup(_Map req, _Map host) {
  final ports = _intersection(req['ports'], host['busy']);
  final options = host.containsKey('candidates')
      ? _diff(
          [
            for (final n in host['candidates'])
              if (n is int && n > 0 && n <= 65535) n,
          ],
          [...host['busy'], ...req['ports']],
        )
      : [];
  return {
    'missing': [
      for (final k in ['sdk', 'runtime'])
        if (!_equal.equals(req[k], host[k])) k,
    ],
    'ports': ports,
    'folders': _diff(req['folders'], host['folders']),
    'shortfall': max<num>(0, req['free'] - host['free']),
    if (host.containsKey('candidates'))
      'alternatives': {
        for (final (i, n) in ports.indexed) '$n': options.elementAtOrNull(i),
      },
  };
}

_Map _retention(List backups, num limit, int count) {
  _check(limit >= 0 && count >= 0 && backups.every((r) => r[1] >= 0));
  final valid = backups
      .where((r) => r[2] == true)
      .sorted((x, y) => _byRow(y, x));
  final keep = [];
  num used = 0;
  for (final row in valid) {
    if (keep.length < count && used + row[1] <= limit) {
      keep.add(row[0]);
      used += row[1] as num;
    }
  }
  final last = valid.firstOrNull?[0];
  if (valid.isNotEmpty && !keep.contains(last))
    return {
      'last': last,
      'keep': [last],
      'bytes': valid.first[1],
      'latest_at_risk': true,
      'blocked': true,
    };
  return {'last': last, 'keep': keep, 'bytes': used, 'latest_at_risk': false};
}

_Map _witness(String operator, String tester, _Map checks) {
  if (checks.containsKey('steps'))
    return {
      ..._witness(operator, tester, checks['steps']),
      'seconds': checks['seconds'],
      'help': checks['help'],
    };
  return {
    'independent':
        operator.isNotEmpty &&
        tester.isNotEmpty &&
        _fold(operator) != _fold(tester),
    'missing': [
      for (final k in ['install', 'restore', 'resume'])
        if (checks[k] != true) k,
    ],
  };
}

dynamic _restoration(int phase, _Map a) {
  switch (phase) {
    case 481:
      return _setup(a['required'], a['host']);
    case 482:
      const allowed = {'theme', 'locale', 'density'};
      final _Map settings = a['settings'];
      return {
        'portable': {
          for (final e in settings.entries)
            if (allowed.contains(e.key) && e.value is String) e.key: e.value,
        },
        'local': settings.keys.whereNot(allowed.contains).sorted(),
      };
    case 483:
      final _Map profile = a['profile'];
      final data = {
        for (final e in profile.entries) (a['rename'][e.key] ?? e.key): e.value,
      };
      _check(data.length == profile.length);
      return {'copy': data, 'matches': _equal.equals(data, a['expected'])};
    case 484:
      return _retention(a['backups'], a['limit'], a['count']);
    case 485:
      _check(_present(a['target']) && a['source'] != a['target']);
      final _Map expected = a['expected'], actual = a['actual'];
      return {
        for (final k in {...expected.keys, ...actual.keys}.sorted())
          if (!_equal.equals(expected[k], actual[k]))
            k: [expected[k], actual[k]],
      };
    case 486:
      final receipts = a['receipts'];
      bool has(dynamic key) =>
          receipts is Map ? receipts.containsKey(key) : receipts.contains(key);
      return {
        for (final key in a['jobs'])
          key: has(key)
              ? 'acknowledged'
              : _present(a['available'])
              ? 'reconcile'
              : 'wait',
      };
    case 487:
      final seen = <dynamic>{};
      return [
        for (final row in a['deliveries'])
          row[1] != a['generation']
              ? 'late'
              : row[2] != true
              ? 'partial'
              : seen.add(row[0])
              ? 'accept'
              : 'duplicate',
      ];
    case 488:
      final records = [
        for (final r in a['records'])
          if (r[0] == a['project'] &&
              r[1].compareTo(a['before']) < 0 &&
              r[2] == true &&
              (r.length == 4 || r.length == 5 && r[4] == false))
            r[3],
      ];
      return {
        'project': a['project'],
        'records': records,
        'sha256': _digestJson(records),
      };
    case 489:
      return _witness(a['operator'], a['tester'], a['checks']);
    case 490:
      final _Map reports = a['reports'];
      final List targets = a['targets'];
      return {
        'missing': _diff(targets, reports.keys.toList()),
        'risks': {
          for (final e in reports.entries)
            if (targets.contains(e.key))
              e.key: [
                ...e.value[2],
                if (e.value[0] != true) 'backup',
                if (e.value[1] > a['max_seconds']) 'timeout',
              ],
        },
      };
    default:
      throw const FormatException();
  }
}
