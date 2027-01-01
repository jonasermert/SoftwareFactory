import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:factory_core/factory_core.dart' show orderHash;
import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

/// Public tool inputs and complete outputs captured from the named legacy
/// tests on 967cf07. The example digests live separately in lab_cases.json.
/// Keep every call, including repeated calls with one field changed.
void main() {
  final rows = (jsonDecode(
    File('test/fixtures/lab_edges.json').readAsStringSync(),
  ) as List).cast<Map<String, dynamic>>();
  final byTest = groupBy(rows, (row) => row['case'] as String);
  test('coverage of the additional lab inputs', () {
    expect(rows, hasLength(388));
    expect(byTest, hasLength(287));
    expect(rows.map((r) => r['phase']).toSet(), hasLength(275));
    expect(rows.where((r) => r['rejected'] == true), hasLength(35));
  });
  for (final entry in byTest.entries) {
    test(entry.key, () async {
      for (final (index, row) in entry.value.indexed) {
        final phase = row['phase'] as int;
        final raw = jsonEncode(row['input']);
        final reason = 'phase $phase, call ${index + 1}';
        expect(
          row.containsKey('result'),
          row['rejected'] != true,
          reason: reason,
        );
        if (row['rejected'] == true) {
          await expectLater(
            Future.sync(() => evaluateLab(phase, raw)),
            throwsFormatException,
            reason: reason,
          );
        } else {
          final reply = await evaluateLab(phase, raw);
          expect(reply['inputHash'], orderHash(row['input']), reason: reason);
          expect(reply['result'], equals(row['result']), reason: reason);
        }
      }
    });
  }
}
