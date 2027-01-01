part of '../../lab.dart';

_Map _role(dynamic version, _Map profile) {
  final fields = {...profile}..remove('required');
  final missing = _diff([
    'types',
    'tools',
    'inputs',
    'outputs',
  ], fields.keys.toList());
  final tools = _diff(profile['required'] ?? [], profile['tools'] ?? []);
  return {
    'version': version,
    'sha256': _digestJson([version, fields]),
    'missing': missing,
    if (profile.containsKey('required')) ...{
      'eligible': tools.isEmpty && missing.isEmpty,
      'missingTools': tools,
    },
  };
}

bool _inScope(String name, List<String> allowed, List<String> denied) {
  final path = p.posix.normalize(name);
  if (path == '.' ||
      name.isEmpty ||
      p.posix.isAbsolute(name) ||
      name.split('/').contains('..') ||
      name.contains('\\') ||
      name.contains(':'))
    return false;
  bool covers(String scope) {
    if (scope.split('/').contains('..') || p.posix.isAbsolute(scope))
      return false;
    final base = p.posix.normalize(scope);
    return base == '.' || base == path || path.startsWith('$base/');
  }

  return allowed.any(covers) && !denied.any(covers);
}

List _context(dynamic feature, num budget, List sources) {
  bool mandatory(dynamic row) => row.length == 5 && row[4] == true;
  final out = <String>{};
  for (final row in [
    ...sources.where(mandatory),
    ...sources.whereNot(mandatory),
  ]) {
    if (out.contains(row[0]) || row[1] != feature) continue;
    final valid = row[3] == true && row[2] > 0 && row[2] <= budget;
    _check(valid || !mandatory(row));
    if (valid) {
      out.add(row[0]);
      budget -= row[2] as num;
    }
  }
  return out.toList();
}

List _effects(List calls, _Map registry) {
  final scoped =
      registry.containsKey('permissions') && registry.containsKey('tools');
  final _Map tools = scoped ? registry['tools'] : registry;
  final allowed = scoped
      ? _strings(registry['permissions']).toSet()
      : <String>{};
  return [
    for (final r in calls)
      {
        'tool': r[0],
        'inputs': r[1],
        'effects': tools[r[0]],
        'unknown': !tools.containsKey(r[0]),
        if (scoped)
          'allowed': tools[r[0]] is List && allowed.containsAll(tools[r[0]]),
      },
  ];
}

dynamic _agents(int phase, _Map a) {
  switch (phase) {
    case 411:
      return _role(a['version'], a['profile']);
    case 412:
      final allow = _strings(a['allowed']), deny = _strings(a['denied']);
      return {
        for (final name in _strings(a['requested']))
          name: _inScope(name, allow, deny),
      };
    case 413:
      return _context(a['feature'], a['budget'], a['sources']);
    case 414:
      return {
        'instructions': [a['owner']],
        'untrusted': [
          for (final item in a['imports']) {'data': item, 'executable': false},
        ],
      };
    case 415:
      return _effects(a['calls'], a['registry']);
    case 416:
      return handoverIssues(a['payload']);
    case 417:
      final prior = <String>[
        a['author'],
        ..._strings(a['prior']),
      ].map(workerIdentity).toSet();
      return [
        for (final e in _entries(a['people']))
          if (e.key.trim().isNotEmpty &&
              !prior.contains(workerIdentity(e.key)) &&
              e.value.contains(a['area']))
            e.key,
      ]..sort();
    case 418:
      final required = _strings(a['criteria']).toSet();
      return [
        for (final [name, suite, cost, _Map result] in a['runs'] as List)
          {
            'name': name,
            'cost': cost,
            'comparable':
                required.isNotEmpty &&
                suite == a['suite'] &&
                _equal.equals(result.keys.toSet(), required) &&
                result.values.every((v) => v is bool),
            'passed': result.values.where((v) => v == true).length,
          },
      ];
    case 419:
      final reasons = checkpointReasons(
        a['spent'],
        a['limit'],
        a['unclear'],
        a['failures'],
      );
      return {
        'resume': reasons.isEmpty ? null : a['cursor'],
        'reasons': reasons,
      };
    case 420:
      final state = Map<String, dynamic>.from(a['initial']);
      for (final [op, key, value] in a['edits'] as List) {
        if (op == 'set') {
          state[key] = value;
        } else {
          _check(op == 'delete');
          state.remove(key);
        }
      }
      return {
        'state': state,
        'matched': orderJson(state) == orderJson(a['expected']),
      };
    default:
      throw const FormatException();
  }
}

List<String> handoverIssues(_Map payload) {
  final issues = [
    for (final k in ['files', 'tests', 'risks', 'questions'])
      if (payload[k] is! List ||
          (['files', 'tests'].contains(k) && payload[k].isEmpty))
        k,
  ];
  if (payload.containsKey('diff') && !issues.contains('files')) {
    final compare = payload['diff'];
    final files = (compare is Map ? compare.keys : compare as List).toSet();
    if (!files.containsAll(payload['files'])) issues.add('files');
  }
  return issues;
}

String workerIdentity(String s) =>
    s.trim().toLowerCase().replaceAll('ß', 'ss').replaceAll('ς', 'σ');

List<String> checkpointReasons(
  num spent,
  num limit,
  dynamic unclear,
  List failures,
) => [
  if (spent >= limit) 'budget',
  if (_present(unclear)) 'unclear',
  if (failures.length >= 2 &&
      _equal.equals(failures.last, failures[failures.length - 2]))
    'repeated',
];
