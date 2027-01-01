import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

void main() {
  final raw = File('test/fixtures/journey_cases.json').readAsStringSync();
  Map<String, dynamic> input(String name) => jsonDecode(raw)[name]['request'];
  for (final entry in {
    'journey_criteria': journeyCriteria,
    'journey_parity': journeyParity,
    'route_replay': replayRoutes,
  }.entries) {
    test('reference output for ${entry.key}', () {
      expect(
        entry.value(input(entry.key)),
        jsonDecode(raw)[entry.key]['expected'],
      );
    });
  }
  test('approval and both demonstrations apply only to the same revision', () {
    final data = input('journey_criteria');
    data['approved'] = journeyCriteria(data)['revisions'];
    expect(journeyCriteria(data)['ready'], true);
    expect(journeyCriteria(data)['complete'], false);
    data['results'] = {
      'open': {
        'revision': data['approved']['open'],
        'passed': true,
        'negativePassed': true,
      },
    };
    expect(journeyCriteria(data)['complete'], true);
    data['steps'][0]['demo'] = 'other';
    expect(journeyCriteria(data)['renew'], ['open']);
    expect(journeyCriteria(data)['complete'], false);
    data['steps'][0].remove('negative');
    expect(journeyCriteria(data)['steps'].single['gaps'], contains('negative'));
  });
  test('contradictions mark both steps and duplicate ids are invalid', () {
    final data = input('journey_criteria');
    data['steps'].add(<String, dynamic>{
      ...data['steps'][0],
      'id': 'second',
      'examples': [
        <String, dynamic>{'input': 'offline', 'output': 'done'},
      ],
    });
    for (final step in journeyCriteria(data)['steps']) {
      expect(step['gaps'], contains('contradiction'));
    }
    data['steps'].add(data['steps'][0]);
    expect(() => journeyCriteria(data), throwsFormatException);
  });
  test('keep only the latest ordered attempt, identify first extra and stale results', () {
    final data = input('journey_parity');
    final runs = data['runs']['web'];
    runs.add(<String, dynamic>{
      ...runs.first,
      'number': 2,
      'steps': [
        ['open', 'ready'],
      ],
    });
    expect(journeyParity(data)['retry'], ['android']);
    runs.last['steps'].add(['extra', 'wrong']);
    expect(journeyParity(data)['targets']['web']['first'], 'extra');
    runs.last['api'] = 'old';
    expect(journeyParity(data)['targets']['web']['state'], 'stale');
    runs.add(runs.last);
    expect(() => journeyParity(data), throwsFormatException);
  });
  test('distinguish unsupported platforms and reject shared accounts', () {
    final data = input('journey_parity');
    data['steps'][0]['actions'].remove('android');
    expect(journeyParity(data)['targets']['android']['state'], 'unsupported');
    expect(journeyParity(data)['retry'], ['web']);
    data['targets']['web']['account'] = 'test-a';
    expect(() => journeyParity(data), throwsFormatException);
  });
  test('defer deep links until login and scrub all tabs at logout', () {
    final data = input('route_replay');
    final report = replayRoutes(data);
    expect((report['trace'] as List).take(2).map((e) => e['path']), [
      '/login',
      '/notes/42',
    ]);
    expect(jsonEncode(report['stacks']), isNot(contains('/notes/')));
    data['events'] = [
      data['events'][0],
      {'op': 'tab', 'tab': 'b'},
      {'op': 'login'},
    ];
    expect(replayRoutes(data)['trace'].last['tab'], 'a');
  });
  test('reject redirect loops, external paths, collisions and malformed parameters', () {
    final data = input('route_replay');
    data['guards'] = <String, dynamic>{'/notes/42': '/', '/': '/notes/42'};
    expect(() => replayRoutes(data), throwsFormatException);
    data.remove('guards');
    for (final path in [
      'https://outside.invalid/',
      '//host',
      '/notes/abc',
      '/notes/\\42',
    ]) {
      data['events'][0]['path'] = path;
      expect(() => replayRoutes(data), throwsFormatException);
    }
    data['events'][0]['path'] = '/notes/42';
    data['routes']['/notes/42'] = {};
    expect(() => replayRoutes(data), throwsFormatException);
  });
}
