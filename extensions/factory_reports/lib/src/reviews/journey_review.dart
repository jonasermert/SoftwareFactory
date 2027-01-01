part of '../../lab.dart';

String journeyDigest(Object? value) => _digestJson(value);
String journeyFixtureJson(Object? value) => _jsonText(value, sorted: false);

_Map journeyCriteria(_Map input) {
  final issues = (input['issues'] as List).toSet();
  final revisions = <String, String>{};
  final first = <(String?, String), (String, String)>{};
  final conflicts = <String>{};
  final rows = <_Map>[];
  for (final _Map step in input['steps']) {
    final String key = step['id'];
    _check(key.isNotEmpty && !revisions.containsKey(key), 'ambiguous step');
    final revision = revisions[key] = journeyDigest(step);
    final alternatives = (step['alternatives'] as List? ?? [])
        .cast<_Map>()
        .toList();
    mergeSort(
      alternatives,
      compare: (a, b) => (a['effort'] as num).compareTo(b['effort']),
    );
    final List links = step['issues'] ?? [], examples = step['examples'] ?? [];
    final gaps = [
      for (final name in ['journey', 'criterion', 'negative', 'demo'])
        if ((step[name] as String? ?? '').trim().isEmpty) name,
      if (links.isEmpty || !issues.containsAll(links)) 'unlinked',
      if (alternatives.any((e) => !_present(e['rollback']) || e['effort'] < 0))
        'alternative',
      if (examples.isEmpty) 'examples',
    ];
    for (final _Map example in examples) {
      _check(example.containsKey('input') && example.containsKey('output'));
      final pair = (
        step['journey'] as String?,
        journeyDigest(example['input']),
      );
      final expected = journeyDigest(example['output']);
      final original = first.putIfAbsent(pair, () => (key, expected));
      if (original.$2 != expected) conflicts.addAll([key, original.$1]);
    }
    final accepted = input['approved']?[key] == revision;
    final result = input['results']?[key];
    rows.add({
      'step': key,
      'gaps': gaps,
      'alternatives': alternatives,
      'accepted': accepted,
      'demonstrated':
          accepted &&
          result?['revision'] == revision &&
          result['passed'] == true &&
          result['negativePassed'] == true,
    });
  }
  for (final row in rows) {
    if (conflicts.contains(row['step'])) row['gaps'].add('contradiction');
    if (row['gaps'].isNotEmpty) row['demonstrated'] = false;
  }
  return {
    'revisions': revisions,
    'steps': rows,
    'renew': [
      for (final row in rows)
        if (!row['accepted']) row['step'],
    ],
    'ready':
        rows.isNotEmpty &&
        rows.every((r) => r['accepted'] && r['gaps'].isEmpty),
    'complete': rows.isNotEmpty && rows.every((r) => r['demonstrated']),
  };
}

_Map journeyParity(_Map input) {
  final _Map targets = input['targets'], runs = input['runs'];
  final steps = (input['steps'] as List).cast<_Map>();
  _check(
    steps.isNotEmpty &&
        targets.isNotEmpty &&
        _present(input['api']) &&
        _present(input['fixture']),
    'incomplete scope',
  );
  final accounts = <String>{}, rows = <String, _Map>{};
  for (final e in targets.entries) {
    final String account = e.value['account'];
    _check(account.isNotEmpty && accounts.add(account), 'non-isolated account');
    final actions = [for (final step in steps) step['actions'][e.key]];
    final missing = [
      for (final (i, action) in actions.indexed)
        if (!_present(action)) steps[i]['name'],
    ];
    final row = rows[e.key] = <String, dynamic>{
      'actions': actions,
      'missing': missing,
      'first': null,
      'state': missing.isEmpty ? 'missing' : 'unsupported',
    };
    if (missing.isNotEmpty) continue;
    int previous = -1;
    for (final _Map attempt in runs[e.key] ?? []) {
      final number = attempt['number'];
      _check(number is int && number > previous, 'unordered attempts');
      previous = number;
      row['first'] = null;
      _check(input.containsKey('commit'));
      if ([
        'api',
        'fixture',
        'commit',
      ].any((k) => !_equal.equals(attempt[k], input[k]))) {
        row['state'] = 'stale';
        continue;
      }
      final List actual = attempt['steps'];
      row['state'] = 'passed';
      for (final (i, step) in steps.indexed) {
        _check(step.containsKey('expected') && step.containsKey('name'));
        if (i >= actual.length ||
            !_equal.equals(actual[i], [step['name'], step['expected']])) {
          row
            ..['state'] = 'different'
            ..['first'] = step['name'];
          break;
        }
      }
      if (actual.length > steps.length && row['state'] == 'passed')
        row
          ..['state'] = 'different'
          ..['first'] = 'extra';
    }
  }
  return {
    'targets': rows,
    'retry': [
      for (final e in rows.entries)
        if (['missing', 'different', 'stale'].contains(e.value['state'])) e.key,
    ],
    'complete': rows.values.every((r) => r['state'] == 'passed'),
  };
}

_Map replayRoutes(_Map input) {
  final _Map routes = input['routes'],
      roots = input['tabs'],
      guards = input['guards'] ?? <String, dynamic>{};
  final String login = input['login'];
  final tabs = {
    for (final e in roots.entries) e.key: [e.value as String],
  };
  String active = input['initialTab'];
  var signed = false;
  (String, String)? pending;
  final private = <String>{}, trace = <_Map>[];
  _Map visit(String path) {
    _check(
      path.startsWith('/') && !path.startsWith('//') && !path.contains('\\'),
      'local route required',
    );
    final found = [
      for (final e in routes.entries)
        if (_navigation(233, {
              'pattern': e.key,
              'url': path,
              'integers': e.value['integers'] ?? [],
            }) !=
            null)
          e.value,
    ];
    _check(found.length == 1, 'unknown or ambiguous path');
    return found.single;
  }

  for (final path in [login, ...tabs.values.map((t) => t.first)]) {
    _check(!_present(visit(path)['private']), 'initial route must be public');
  }
  for (final event in input['events']) {
    final op = event['op'];
    if (op == 'tab') active = event['tab'];
    var stack = tabs[active]!;
    switch (op) {
      case 'open' || 'cold' || 'reload' || 'link':
        final resolved = _navigation(234, {
          'start': event['path'],
          'links': guards,
        });
        _check(!resolved['loop'], 'redirect cycle');
        String path = resolved['path'].last;
        if (_present(visit(path)['private'])) {
          private.add(path);
          if (!signed) {
            pending = (active, path);
            path = login;
          }
        }
        if (op == 'reload') {
          stack.last = path;
        } else if (stack.last != path) {
          stack.add(path);
        }
      case 'login':
        signed = true;
        if (pending != null) {
          active = pending.$1;
          stack = tabs[active]!;
          if (stack.last == login) stack.removeLast();
          stack.add(pending.$2);
          pending = null;
        }
      case 'logout':
        signed = false;
        pending = null;
        for (final e in tabs.entries) {
          e.value.removeWhere((p) => private.contains(p) || p == login);
          if (e.value.isEmpty) e.value.add(roots[e.key]);
        }
        stack.add(login);
      case 'back':
        if (stack.length > 1) stack.removeLast();
      case 'tab':
        break;
      default:
        throw const FormatException('unknown event');
    }
    trace.add({'tab': active, 'path': tabs[active]!.last, 'signed': signed});
  }
  return {
    'trace': trace,
    'stacks': tabs,
    'pending': pending != null,
    'guards': [
      for (final key in guards.keys.sorted()) [key, guards[key]],
    ],
  };
}
