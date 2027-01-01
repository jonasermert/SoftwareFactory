import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/factory_reports.dart';
import 'package:test/test.dart';

void main() {
  test("incomplete integrity rules explicitly report omissions", () {
    final partial = bundleIntegrity({}, rules: {}).single;
    expect(partial["missing"], List.generate(9, (i) => 191 + i));
    expect(partial["findings"], isEmpty);
    final bad = bundleIntegrity({
      "runs": [
        {"id": "broken", "state": "passed"},
      ],
    }).single;
    expect(bad["missing"], containsAll([194, 199]));
    expect(bad["findings"], contains("197"));
    expect(bad["sha256"], isNot(partial["sha256"]));
  });
  // The roadmap contract calls every evaluator with an empty
  // project. Pin the date and clock for byte-independent JSON comparisons.
  final empty = jsonDecode(File('test/fixtures/empty_reports.json').readAsStringSync());
  for (var phase = 101; phase <= 200; phase++) {
    test('phase $phase · empty project', () {
      final input = Map<String, dynamic>.from(empty['input']);
      final actual = jsonDecode(jsonEncode(evaluateReport(phase, input)));
      expect(actual, isA<List>());
      expect(actual, empty['output']['$phase']);
      expect(input, empty['input']);
      if (phase == 200) {
        expect(actual.single['missing'], isEmpty);
        expect(actual.single['findings'], hasLength(9));
      }
    });
  }
  final cases =
      jsonDecode(File('test/fixtures/reports.json').readAsStringSync()) as List;
  test('all analysis phases have a baseline and exported metadata', () {
    expect(cases.map((v) => v[0]).toSet(), {
      for (int n = 101; n <= 200; n++) n,
    });
    expect(reportDescriptions.keys.toSet(), {
      for (int n = 101; n <= 200; n++) n,
    });
    expect(reportGroups.length, 10);
  });
  for (final (index, entry) in cases.indexed) {
    final [phase, data, expected] = entry as List;
    test('phase $phase example $index', () {
      expect(jsonDecode(jsonEncode(evaluateReport(phase, data))), expected);
    });
  }
}
