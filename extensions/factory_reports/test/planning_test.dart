import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_reports/factory_reports.dart';
import 'package:test/test.dart';

void main() {
  test(
    'all installed phases match the original issue catalog and section names',
    () {
      final rows = [
        for (final entry in phaseOverview('', null, 0, {})['entries'])
          <String, dynamic>{
            'number': entry['issue'],
            'state': 'OPEN',
            'title': 'Phase ${entry["phase"]} · Test',
          },
      ];
      expect(rows, hasLength(819));
      expect(
        orderHash(phaseQueue(rows.reversed.toList())),
        'a762f00fe7484f0b3b6a9cff9f9b0b79c8b7d056ede28aad1eec8bfa67410ce1',
      );
      rows[0]['state'] = 'CLOSED';
      rows[1]['title'] = 'Phase 1000 · falsch';
      rows[2]['title'] = 'Other tasks';
      final result = phaseQueue(rows);
      expect(result['matched'], 816);
      expect(result['unresolved'], hasLength(2));
      expect(result['release'], isNull);
      expect(() => phaseQueue([rows.first, rows.first]), throwsFormatException);
      expect(
        () => phaseQueue([
          {'number': 1, 'state': 'merged'},
        ]),
        throwsFormatException,
      );
    },
  );
  group('role preview', () {
    late Map<String, dynamic> input;
    setUp(() {
      input = jsonDecode(
        File('../../docs/portfolio-example.json').readAsStringSync(),
      );
    });
    Map<String, dynamic> view([String role = 'mobile']) =>
        portfolioPlan(input, role, 'android');
    test(
      'split shared cents before filtering the role and omit hidden owners',
      () {
        for (final (role, name, count, cents, hidden) in [
          ('mobile', 'app', 3, 51, 'Sam'),
          ('library', 'kit', 1, 50, 'Mia'),
        ]) {
          final report = view(role);
          expect(report['projects'].keys, [name]);
          expect(jsonEncode(report), isNot(contains(hidden)));
          expect(report['active'], count);
          expect(report['cost_cents'], cents);
          for (final key in ['current', 'scenario']) {
            final List rows = report[key]['rows'];
            expect(rows, hasLength(count));
            expect(rows.map((item) => item['project']).toSet(), {name});
          }
        }
        expect(view('lead')['cost_cents'], 101);
        expect(view('guest')['projects'], isEmpty);
      },
    );
    test('critical chain includes lane contention, negative slack and capacity delta', () {
      final result = view();
      expect(result['current']['critical'], ['a', 'b', 'c']);
      expect(result['current']['rows'].last['slack'], -2);
      expect(result['saved_minutes'], 10);
      expect(view('library')['current']['finish'], 16);
    });
    test('cycles, hidden or missing dependencies fail closed', () {
      for (final dep in ['c', 'd', 'unknown']) {
        input['queue'][0]['after'] = [dep];
        expect(
          () => view(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'reason',
              contains('prerequisite'),
            ),
          ),
        );
      }
    });
    test('require available workers', () {
      input['capacity']['web'] = [];
      expect(() => view(), throwsFormatException);
    });
    test('skip completed work', () {
      input['queue'][2]['state'] = 'done';
      expect(view()['active'], 2);
    });
    test('reject negative amounts and duplicate jobs', () {
      input['builds'][0]['cents'] = -1;
      expect(() => view(), throwsFormatException);
      input['builds'][0]['cents'] = 0;
      input['queue'].add(input['queue'][0]);
      expect(() => view(), throwsFormatException);
    });
  });
}
