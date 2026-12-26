import 'dart:convert';

import 'package:test/test.dart';

import '../compare_test_results.dart';

void main() {
  const title = r'real $browser exercises a contract';
  const path = 'packages/factory_browser/test/probe_test.dart';
  final start = {'type': 'start'};
  final end = {'type': 'done', 'success': true};
  final register = {
    'type': 'testStart',
    'test': {
      'id': 4,
      'metadata': {'skip': false},
      'name': 'group compares rows',
      'url': 'file:///checkout/$path',
      'line': 5,
    },
  };
  final finish = {
    'type': 'testDone',
    'testID': 4,
    'hidden': false,
    'skipped': false,
    'result': 'success',
  };
  List<Execution> parse(List<Map> events) => readRun(events.map(jsonEncode));
  test('matches visible completion by identity, suite, location and name', () {
    final events = parse([start, register, finish, end]);
    expect(matchTests(events, path, 5, 'compares rows'), [4]);
    expect(
      () => matchTests(events, path, 6, 'compares rows'),
      throwsFormatException,
    );
    expect(
      () => matchTests(events, 'other/$path', 5, 'compares rows'),
      throwsFormatException,
    );
    expect(
      () => matchTests(events, path, 5, 'pares rows'),
      throwsFormatException,
    );
  });
  test('rejects incomplete, repeated, failed, skipped and hidden evidence', () {
    for (final events in <List<Map>>[
      [start, register, finish],
      [start, register, end],
      [start, finish, end],
      [start, register, finish, finish, end],
      [start, register, finish, register, finish, end],
      [
        start,
        register,
        finish,
        {...end, 'success': false},
      ],
      [start, register, finish, end, end],
      for (final change in [
        {'result': 'error'},
        {'testID': 3},
        {'skipped': true},
        {'hidden': true},
      ])
        [
          start,
          register,
          {...finish, ...change},
          end,
        ],
    ]) {
      expect(
        () => parse(events),
        throwsFormatException,
        reason: events.toString(),
      );
    }
  });
  test('requires every generated invocation at the declaration', () {
    final events = [
      for (final (i, name) in ['chromium', 'firefox', 'webkit'].indexed)
        (
          id: i,
          path: '/source/$path',
          line: 9,
          name: 'real $name exercises a contract',
        ),
    ];
    expect(matchTests(events, path, 9, title), [0, 1, 2]);
    expect(
      () => matchTests(events.sublist(1), path, 9, title),
      throwsFormatException,
    );
    expect(() => variants(r'unknown $loop').toList(), throwsFormatException);
  });
  test('reads qualified Python results even with output from the server', () {
    const log =
        'test_one (test_a.A.test_one) ... request\nok\n'
        'test_two (test_a.A.test_two) ... ok\n\n------\nRan 2 tests in 0.1s\n\nOK\n';
    expect(referenceResults(log), {'test_a.A.test_one', 'test_a.A.test_two'});
    for (final damaged in [
      log.replaceFirst('request\nok', 'request\nskipped'),
      log.replaceFirst('... ok', '... FAILED'),
      log.replaceFirst('Ran 2', 'Ran 3'),
      log.replaceFirst('OK', 'FAILED'),
      log.replaceFirst('test_a.A.test_two', 'test_a.A.test_one'),
    ]) {
      expect(() => referenceResults(damaged), throwsFormatException);
    }
  });
}
