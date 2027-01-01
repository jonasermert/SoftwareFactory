import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_reports/factory_reports.dart';
import 'package:test/test.dart';

void main() {
  test(
    'the screen reader rehearsal cannot certify self-review or missed speech',
    () {
      final guide = File('../../docs/projects/issue-proofs.md')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');
      final fixture = guide.split('```json\n')[1].split('\n```').first;
      final result = evaluateTrial(665, fixture);
      expect(result['issue'], 922);
      expect(result['failed'], [
        'independent',
        'keyboard',
        'spoken',
        'resolved',
      ]);
      expect(result['release'], isNull);

      // Keep every other observation valid to exercise each blocker separately.
      final example = evaluateTrial(665);
      final negative = jsonDecode(fixture);
      for (final entry in {
        'independent': {'tester': example['author']},
        'keyboard': {'actual': negative['actual']},
        'spoken': {'reader': false},
        'resolved': {'blockers': 1},
      }.entries) {
        final report = evaluateTrial(
          665,
          jsonEncode({...example, ...entry.value}),
        );
        expect(report['failed'], [entry.key]);
        expect(report['release'], isNull);
      }
    },
  );

  final cases =
      jsonDecode(File('test/fixtures/trial_cases.json').readAsStringSync()) as Map;
  for (final entry in cases.entries) {
    final n = int.parse(entry.key);
    test('phase block $n reproduces Python examples and changed inputs', () {
      final sample = evaluateTrial(n);
      final raw = jsonEncode(sample);
      expect(
        orderHash([for (int i = n; i < n + 10; i++) evaluateTrial(i, raw)]),
        entry.value['examples'],
      );
      final changed = sample.map(
        (key, v) => MapEntry(key, switch (v) {
          List() => [],
          bool() => !v,
          int() => 0,
          double() => 0.0,
          _ => v,
        }),
      );
      expect(evaluateTrial(n, jsonEncode(changed)), entry.value['changed']);
      expect(() => evaluateTrial(n, '{}'), throwsFormatException);
      expect(
        () => evaluateTrial(n, jsonEncode({...sample, 'extra': 'unexpected'})),
        throwsFormatException,
      );
    });
  }
  test('reject duplicate fields, negative and non-finite numbers, boolean masquerading as int and unknown phases', () {
    final sample = evaluateTrial(541);
    for (final value in [-1, 0.0, true, null]) {
      expect(
        () => evaluateTrial(541, jsonEncode({...sample, 'untracked': value})),
        throwsFormatException,
      );
    }
    expect(
      () => evaluateTrial(
        541,
        '{"before":"changed",${jsonEncode(sample).substring(1)}',
      ),
      throwsFormatException,
    );
    expect(() => evaluateTrial(541, '{"value":1e9999}'), throwsFormatException);
    expect(() => evaluateTrial(540), throwsFormatException);
    expect(() => evaluateTrial(1001), throwsFormatException);
    expect(
      () => evaluateTrial(
        611,
        jsonEncode({...evaluateTrial(611), 'observed': '2026-02-31'}),
      ),
      throwsFormatException,
    );
  });
}
