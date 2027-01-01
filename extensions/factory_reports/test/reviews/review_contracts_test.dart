import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

void main() {
  // Captured at 13439eb before retiring the commands. A single legacy test
  // can call review more than once, for example before and after approval.
  final rows = <Map<String, dynamic>>[
    for (final suite in [
      'operations_review',
      'test_review',
      'review_regression',
    ])
      ...(jsonDecode(
        File('test/fixtures/${suite}_cases.json').readAsStringSync(),
      ) as List).cast<Map<String, dynamic>>(),
  ];
  test('every operator review command has its original regression cases', () {
    expect(rows, hasLength(100));
    expect(rows.where((r) => r['reject'] == true), hasLength(12));
    expect({for (final row in rows) (row['name'], row['case'])}, hasLength(88));
    expect({
      for (final row in rows) (row['name'] as String).replaceAll('_', '-'),
    }, unorderedEquals(reviewCommands.keys));
  });
  for (final (index, row) in rows.indexed) {
    test('test_${row['name']}.test_${row['case']} reference #$index', () {
      final name = (row['name'] as String).replaceAll('_', '-');
      Object run() => reviewCommands[name]!(row['input']);
      if (row['reject'] == true) {
        expect(run, throwsFormatException);
      } else {
        expect(run(), row['expected']);
      }
    });
  }
}
