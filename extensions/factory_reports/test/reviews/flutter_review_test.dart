import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

void main() {
  final raw = File('test/fixtures/flutter_cases.json').readAsStringSync();
  Map<String, dynamic> request(String name) => jsonDecode(raw)[name]['request'];
  for (final entry in <String, Object Function(Map<String, dynamic>)>{
    'theme_tokens': themeTokens,
    'semantics_review': reviewSemantics,
    'frame_budgets': frameBudgets,
  }.entries) {
    test('complete original ${entry.key} example', () {
      expect(
        entry.value(request(entry.key)),
        jsonDecode(raw)[entry.key]['expected'],
      );
    });
  }
  test('check generated contrast and retain theme input revisions', () {
    final data = request('theme_tokens');
    final revision = themeTokens(data)['revision'];
    data['spacing']['gap'] = 12;
    expect(themeTokens(data)['revision'], isNot(revision));
    data['modes']['dark']['text'] = 'ink';
    expect(themeTokens(data)['blocked'], contains('dark.text'));
  });
  test(
    'reject brand cycles, CSS fragments, dimensions and unsupported weights',
    () {
      for (final mutate in <void Function(Map)>[
        (d) => d['brand']['ink'] = r'$ink',
        (d) => d['radii']['card;'] = 2,
        (d) => d['spacing']['gap'] = -1,
        (d) => d['fonts']['body'][1] = 450,
      ]) {
        final data = request('theme_tokens');
        mutate(data);
        expect(() => themeTokens(data), throwsFormatException);
      }
    },
  );
  test('exclude field values, labels and non-public actions from repeated controls', () {
    final data = request('semantics_review');
    final nodes = data['pages'][0]['nodes'];
    nodes[0]['value'] = 'secret';
    nodes[0]['actions'].add('private-action');
    nodes.add({...nodes[1], 'id': 'c', 'label': ' save '});
    final report = reviewSemantics(data);
    expect(
      jsonEncode(report),
      isNot(
        matches(RegExp('secret|save|private-action', caseSensitive: false)),
      ),
    );
    expect(report['pages'].single['duplicates'], [
      [1, 2],
    ]);
    expect(report['tasks'].single['cause'], 'ambiguousAction');
  });
  test(
    'dialog focus, reduced motion and tab order remain independent findings',
    () {
      final data = request('semantics_review');
      final page = data['pages'][0];
      page['dialogs'][0]['after'] = 'a';
      page['motion']['animated'] = true;
      page['actual'] = ['b', 'a'];
      expect((reviewSemantics(data)['tasks'] as List).map((t) => t['cause']), [
        'dialogFocus',
        'reducedMotion',
        'tabOrder',
      ]);
    },
  );
  test('baseline groups cannot cross devices, modes or refresh rates', () {
    for (final change in [
      {'device': 'tablet'},
      {'mode': 'warm'},
      {'hz': 120},
    ]) {
      final data = request('frame_budgets');
      data['runs'][1].addAll(change);
      final last = frameBudgets(data).last;
      expect(last['previous'], isNull);
      expect(last['recovered'], isEmpty);
      if (change.containsKey('hz')) expect(last['over'], contains('slow'));
    }
  });
  test(
    'measure population deviation, memory on return ten and median limits',
    () {
      final data = request('frame_budgets');
      data['runs'][1]['commit'] = 'a';
      final row = frameBudgets(data).single;
      expect(row['metrics']['interactive'], {'median': 450, 'deviation': 50});
      expect(row['metrics']['growth']['median'], 1);
      expect(row['over'], isEmpty);
    },
  );
  test(
    'invalid timelines, missing memory, frame columns and unknown limits fail',
    () {
      for (final mutate in <void Function(Map)>[
        (d) => d['runs'][0]['firstMs'] = 600,
        (d) => d['runs'][0]['memory'] = [],
        (d) => d['runs'][0]['frames'] = [
          [1],
        ],
        (d) => d['limits']['unknown'] = 1,
      ]) {
        final data = request('frame_budgets');
        mutate(data);
        expect(() => frameBudgets(data), throwsFormatException);
      }
    },
  );
}
