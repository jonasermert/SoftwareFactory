part of '../../lab.dart';

dynamic _scenario(dynamic given, String when, String then) {
  final fixture = given is _Map ? given['fixture'] : given;
  final words = {'Given': fixture, 'When': when, 'Then': then};
  final gaps = [
    for (final e in words.entries)
      if (e.value.trim().isEmpty) e.key,
  ];
  if (gaps.isNotEmpty) return {'questions': gaps, 'ready': false};
  final scenario = words.entries
      .map((e) => '${e.key} ${_lines(e.value).join(' ')}')
      .join('\n');
  if (given is! _Map) return scenario;
  // This is the explicitly unready widget-test proposal in the published
  // contract. It cannot count as passed before the project fixture is supplied.
  String literal(String text) => _jsonText(text).replaceAll(r'$', r'\$');
  final source =
      """import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(${literal(scenario)}, (tester) async {
    // TODO Pump the approved fixture before running this step.
    await tester.tap(find.text(${literal(when)}));
    await tester.pumpAndSettle();
    expect(find.text(${literal(then)}), findsOneWidget);
  }, skip: true);
}""";
  return {
    'scenario': scenario,
    'dart': source,
    'ready': false,
    'questions': ['Fixture einbinden'],
  };
}

dynamic _demo(dynamic approved, List steps) {
  if (approved is! _Map)
    return [
      for (final step in steps)
        if (approved.contains(step[1]) &&
            ['open', 'edit', 'save', 'reset', 'close'].contains(step[0]))
          step,
    ];
  const transitions = {
    ('closed', 'open'): 'visible',
    ('visible', 'edit'): 'editing',
    ('editing', 'save'): 'saved',
    ('saved', 'close'): 'closed',
    ('visible', 'close'): 'closed',
  };
  final states = <String, String>{}, trace = [];
  for (final [String action, String key] in steps) {
    final row = approved[key];
    _check(row != null && row['approved'] == true && row['synthetic'] == true);
    final state = action == 'reset'
        ? 'closed'
        : transitions[(states[key] ?? 'closed', action)]!;
    states[key] = state;
    trace.add({'fixture': key, 'action': action, 'state': state});
  }
  return {'trace': trace, 'states': states};
}

dynamic _product(int phase, _Map a) {
  switch (phase) {
    case 401:
      final fields = {
        for (final k in ['project', 'audience', 'change', 'success']) k: a[k],
      };
      final missing = [
        for (final e in fields.entries)
          if (e.value.trim().isEmpty) e.key,
      ];
      return {
        'draft': fields,
        'missing': missing,
        if (missing.isEmpty) 'revision': _digestJson(fields),
      };
    case 402:
      final List steps = a['steps'];
      return [
        for (final (i, s) in steps.indexed)
          {
            'id': i,
            'action': s,
            'next': i + 1 < steps.length ? i + 1 : null,
            'alternative': a['alternatives']['$i'],
            'cancel': a['cancel'],
          },
      ];
    case 403:
      return _scenario(a['given'], a['when'], a['then']);
    case 404:
      final out = <String, List>{};
      for (final journey in _entries(a['journeys'])) {
        final _Map row = journey.value;
        final missing = {'load_ms', 'offline', 'accessibility'}
          ..removeAll(row.keys);
        for (final e in row.entries) {
          if (e.value is _Map) {
            for (final field in ['unit', 'method']) {
              if ((e.value[field] ?? '').trim().isEmpty)
                missing.add('${e.key}.$field');
            }
          } else if (e.value == null || e.value == '') {
            missing.add(e.key);
          }
        }
        out[journey.key] = missing.sorted();
      }
      return out;
    case 405:
      final blocked = <String, List>{};
      for (final row in a['decisions']) {
        if (row[1] != true) {
          for (final task in row[2]) {
            (blocked[task] ??= []).add(row[0]);
          }
        }
      }
      return blocked;
    case 406:
      final options = List.of(a['solutions'] as List);
      mergeSort(options, compare: (x, y) => x[1].compareTo(y[1]));
      _check(options.every((row) => row[1] >= 0));
      return [
        for (final r in options)
          {
            'name': r[0],
            'hours': r[1],
            'rollback': r[2],
            'missing': _diff(a['platforms'], r[3]),
            if (r.length == 5) 'risk': r[4],
          },
      ];
    case 407:
      return [
        for (final r in a['sections'])
          {
            'section': r[0],
            'demo': r[1],
            'tests': r[2],
            'incomplete':
                r[1].trim().isEmpty ||
                !_strings(r[2]).any((s) => s.trim().isNotEmpty),
          },
      ];
    case 408:
      return {
        for (final key in packageChanges(a['old'], a['new']).keys)
          key: a['proofs'][key] ?? [],
      };
    case 409:
      return _demo(a['approved'], a['steps']);
    case 410:
      final _Map results = a['results'], limits = a['limits'];
      return [
        for (final key in a['criteria'])
          {
            'criterion': key,
            'result': results[key],
            'limit': limits[key],
            if (results[key] is _Map)
              'open':
                  results[key]['technical'] != true ||
                  results[key]['product'] != true ||
                  _present(limits[key]),
          },
      ];
    default:
      throw const FormatException();
  }
}
