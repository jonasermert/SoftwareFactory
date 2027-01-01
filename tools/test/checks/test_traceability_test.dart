import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The Python and React version is gone. These records still name the Dart test
/// that took over each old case, so a renamed or deleted Dart test must show up.
void main() {
  final suitePath = RegExp(
    r'^(?:tools|(?:packages|apps|extensions)/\w+)/test/(?:\w+/)*\w+_test\.dart$',
  );
  // These suites compared both versions and were removed together with them.
  const retired = {
    'packages/factory_browser/test/route_matrix_test.dart',
    'packages/factory_quality/test/live_reference_test.dart',
  };

  test('the review index links existing Dart suites', () {
    final link = RegExp(r'\[[^\]]+\]\(\.\./\.\./([^)]+_test\.dart)\)');
    final targets = link
        .allMatches(
          File('docs/contracts/test-traceability.md').readAsStringSync(),
        )
        .map((match) => match[1]!)
        .toSet();
    expect(targets, isNotEmpty);
    for (final target in targets) {
      expect(target, matches(suitePath));
      expect(p.posix.normalize(target), target);
      expect(File(target).existsSync(), isTrue, reason: target);
    }
  });

  test('each former Python test names one existing Dart test', () {
    final summary = File('docs/contracts/test-traceability.md')
        .readAsLinesSync();
    final table = File('docs/contracts/test-cases.tsv').readAsLinesSync();
    expect(
      table.removeAt(0),
      'reference\tmethod\tdart_suite\tdeclaration\tintegration',
    );
    final indexed = <String>{};
    final suites = <String, List<String>>{};
    final declaration = RegExp(
      r"""(?:^|\s)(?:test|testWidgets)\(\s*(['"])([^\n]+?)\1\s*,""",
      multiLine: true,
    );
    for (final line in table) {
      final fields = line.split('\t');
      expect(fields, hasLength(5), reason: line);
      final [source, method, suite, title, integration] = fields;
      expect(indexed.add('$source\t$method'), isTrue, reason: line);
      expect(
        summary.singleWhere(
          (row) => row.startsWith('| [') && row.contains('/$source)'),
        ),
        contains('/$suite)'),
        reason: line,
      );
      expect(suite, matches(suitePath));
      if (retired.contains(suite)) {
        expect(File(suite).existsSync(), isFalse, reason: suite);
        continue;
      }
      final tests = suites.putIfAbsent(
        suite,
        () => declaration
            .allMatches(File(suite).readAsStringSync())
            .map((match) => match[2]!)
            .toList(),
      );
      expect(tests.where((name) => name == title), hasLength(1), reason: line);
      if (integration != '-') {
        expect(
          integration,
          matches(r'^tools/checks/check_flutter_(engine|schedule)\.dart$'),
        );
        expect(File(integration).existsSync(), isTrue);
      }
    }
    expect(indexed, hasLength(358));
  });
}
