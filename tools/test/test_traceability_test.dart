import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../migration_audit.dart';

void main() {
  late final inventory = audit(Directory.current);

  test('review index covers every tracked reference and links real Dart suites', () async {
    final doc = File('docs/contracts/test-traceability.md');
    final rows = doc.readAsLinesSync().where((line) => line.startsWith('| '));
    final sources = <String>[];
    final titles = <String>[];
    final link = RegExp(r'\[([^\]]+)\]\(\.\./\.\./([^)]+)\)');
    for (final row in rows) {
      final cells = row.split('|').map((v) => v.trim()).toList();
      expect(cells, hasLength(5), reason: row);
      final key = cells[1];
      if (['Source', 'Reference title', '---'].contains(key)) continue;
      if (key.startsWith('[')) {
        final source = link.firstMatch(key)!.group(2)!;
        expect(File(source).existsSync(), isTrue, reason: source);
        sources.add(source);
      } else {
        titles.add(key);
      }
      expect(cells[2], isNotEmpty);
      for (final suite in cells[3].split(', ')) {
        final match = link.firstMatch(suite);
        expect(match?.group(0), suite);
        final target = match!.group(2)!;
        expect(p.posix.normalize(target), target);
        expect(
          target,
          matches(
            r'^(?:tools|(?:packages|apps|extensions)/\w+)/test/\w+_test\.dart$',
          ),
        );
        expect(File(target).existsSync(), isTrue, reason: target);
      }
    }
    final report = await inventory;
    expect(
      sources,
      unorderedEquals(report.groups['Python tests'] ?? <String>[]),
    );
    final contracts = jsonDecode(
      File('docs/contracts/browsers.json').readAsStringSync(),
    ) as Map;
    expect(titles, contracts.values.cast<List>().expand((v) => v).toList());
  });

  test(
    'each Python test has one named, existing Dart comparison target',
    () async {
      final report = await inventory;
      final methods = <String>[];
      final reference = RegExp(
        r'^(?:class (\w+)|    (?:async )?def (test_\w+)\()',
      );
      final summary = File('docs/contracts/test-traceability.md')
          .readAsLinesSync();
      for (final path in report.groups['Python tests']!) {
        String? owner;
        for (final line in File(path).readAsLinesSync()) {
          final match = reference.firstMatch(line);
          if (match == null) continue;
          if (match[1] != null) {
            owner = match[1];
          } else {
            expect(owner, isNotNull, reason: path);
            methods.add('$path\t$owner.${match[2]}');
          }
        }
      }

      final table = File('docs/contracts/test-cases.tsv').readAsLinesSync();
      expect(
        table.removeAt(0),
        'reference\tmethod\tdart_suite\tdeclaration\tintegration',
      );
      final indexed = <String>[];
      final suites = <String, List<String>>{};
      final declaration = RegExp(
        r'''(?:^|\s)(?:test|testWidgets)\(\s*(['"])([^\n]+?)\1\s*,''',
        multiLine: true,
      );
      for (final line in table) {
        final fields = line.split('\t');
        expect(fields, hasLength(5), reason: line);
        final [source, method, suite, title, integration] = fields;
        indexed.add('$source\t$method');
        final summaryRow = summary.singleWhere(
          (row) => row.startsWith('| [') && row.contains('(../../$source)'),
        );
        expect(summaryRow, contains('(../../$suite)'), reason: line);
        expect(
          suite,
          matches(
            r'^(?:tools|(?:packages|apps|extensions)/\w+)/test/\w+_test\.dart$',
          ),
        );
        final tests = suites.putIfAbsent(
          suite,
          () => declaration
              .allMatches(File(suite).readAsStringSync())
              .map((match) => match[2]!)
              .toList(),
        );
        expect(
          tests.where((name) => name == title),
          hasLength(1),
          reason: line,
        );
        if (integration != '-') {
          expect(
            integration,
            matches(r'^tools/check_flutter_(engine|schedule)\.dart$'),
          );
          expect(File(integration).existsSync(), isTrue);
        }
      }
      expect(indexed.toSet(), hasLength(indexed.length));
      expect(indexed, unorderedEquals(methods));
    },
  );
}
