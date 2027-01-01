import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/factory_reports.dart';
import 'package:test/test.dart';

void main() {
  late Map<String, dynamic> input, job, run;
  setUp(() {
    input = jsonDecode(
      File('../../docs/automation-example.json').readAsStringSync(),
    );
    job = input['jobs'][0];
    run = job['attempts'][0];
  });
  test('paired costs include retries and sum queue durations in UTC', () {
    final result = compareAutomation(input);
    expect(result['saved_s'], 380);
    expect(result['paired_cents'], 40);
    expect(result['pairs'].single['retries'], 1);
    expect(result['pairs'].single['queue_s'], 45);
    expect(result['small_sample'], true);
    expect(result['findings'], {'high': 1, 'false_positive': 1});
    expect(result['budget_warning'], false);
    run['started'] = '2026-12-01T11:00:30.125+01:00';
    expect(compareAutomation(input)['pairs'].single['queue_s'], 45.125);
  });
  test('scope mismatch excludes savings but retains known spend', () {
    run['scope'] = 'cart-v1';
    final result = compareAutomation(input);
    expect(result['saved_s'], isNull);
    expect(result['known_cents'], 40);
    expect(result['excluded'].single['reason'], 'scope');
  });
  test('missing evidence retains partial costs and flags missing amounts', () {
    for (final key in [
      'manual_s',
      'cost_cents',
      'started',
      'queued',
      'rework_s',
    ]) {
      final before = run.remove(key);
      final result = compareAutomation(input);
      expect(result['saved_s'], isNull);
      expect(result['budget_warning'], key == 'cost_cents');
      run[key] = before;
    }
  });
  test('unfinished jobs do not contribute savings', () {
    job['completed'] = false;
    expect(compareAutomation(input)['saved_s'], isNull);
  });
  test('actual loss and forecast overrun', () {
    job['baseline']['manual_s'] = 100;
    input['minimum_pairs'] = 1;
    input['next_cents'] = 61;
    final result = compareAutomation(input);
    expect(result['saved_s'], -120);
    expect(result['small_sample'], false);
    expect(result['budget_warning'], true);
  });
  test('reject invalid amounts, identities and timestamps', () {
    for (final (key, value) in [
      ('cost_cents', -1),
      ('manual_s', false),
      ('id', 'run2'),
      ('started', '2026-12-01T09:00:00Z'),
      ('queued', '2026-12-01'),
      ('queued', '2026-02-31T12:00:00Z'),
    ]) {
      final old = run[key];
      run[key] = value;
      expect(
        () => compareAutomation(input),
        throwsFormatException,
        reason: key,
      );
      run[key] = old;
    }
  });
  test('pending reviews are grouped separately', () {
    run['findings'][0]['review'] = 'pending';
    expect(compareAutomation(input)['findings']['pending'], 1);
    run['findings'][0]['severity'] = 'unknown';
    expect(() => compareAutomation(input), throwsFormatException);
  });
  test('patch subtotals retain trailing zeros and round half-even', () {
    const plan = {
      'issue': 1,
      'base': 'a',
      'durationMs': 15,
      'patchSha256': 'digest',
      'rollback': true,
    };
    Map<String, dynamic> result(List<String> values) => patchCost(plan, {
      'issue': 1,
      'base': 'a',
      'patch': 'digest',
      'author': 'a',
      'reviewer': 'B',
      'targets': {'windows': true, 'web': true},
      'costs': <String, dynamic>{
        for (final (i, value) in values.indexed) '$i': value,
      },
      'currency': 'EUR',
      'blockers': [],
      'feedback': 'approved',
    }, 'digest');
    for (final (values, text) in [
      (['0.10', '0.20'], '0.30'),
      (
        [
          '6217614e15',
          '3071851054286375809e19',
          '76276227377e-51',
          '673367358199413355613104986918287097847446921e4',
        ],
        '6.733673582024852066673913633E+48',
      ),
      (['1E+3', '0'], '1000'),
      (['1.00E-10'], '1.00E-10'),
      (['0e-8'], '0E-8'),
      (['12345678901234567890123456785'], '1.234567890123456789012345678E+28'),
      (['12345678901234567890123456795'], '1.234567890123456789012345680E+28'),
    ]) {
      final row = result(values);
      expect(row['knownSubtotal'], text);
      expect(row['blockers'], isEmpty);
      expect(row['release'], isNull);
    }
    for (final value in ['NaN', 'Infinity', '-1', '1e1000000']) {
      expect(() => result([value]), throwsFormatException);
    }
  });
}
