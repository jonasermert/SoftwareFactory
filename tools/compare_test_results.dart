import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// The JSON file reporter uses IDs local to one invocation. A loading or
/// setup event can have a successful result without running any visible test.
typedef Execution = ({int id, String path, int line, String name});

List<Execution> readRun(Iterable<String> lines) {
  final starts = <int, Map>{};
  final ids = <int>{};
  final results = <Execution>[];
  bool started = false, done = false;
  for (final line in lines) {
    final event = jsonDecode(line) as Map;
    if (done || (!started && event['type'] != 'start')) {
      throw const FormatException('Unexpected event outside test run');
    }
    switch (event['type']) {
      case 'start':
        if (started) throw const FormatException('Repeated start');
        started = true;
      case 'testStart':
        final test = event['test'] as Map;
        final id = test['id'] as int;
        if (!ids.add(id)) throw FormatException('Duplicate test $id');
        starts[id] = test;
      case 'testDone':
        final id = event['testID'] as int;
        final test = starts.remove(id);
        if (test == null ||
            event['result'] != 'success' ||
            event['skipped'] != false ||
            test['metadata']['skip'] != false) {
          throw FormatException('Unmatched, failed or skipped test $id');
        }
        if (event['hidden'] == true) continue;
        final url = Uri.parse(test['url'] as String);
        if (url.scheme != 'file' || event['hidden'] != false) {
          throw FormatException('Missing source or visibility for test $id');
        }
        // Never open a filename supplied by the reporter.
        results.add((
          id: id,
          path: p.posix.normalize(url.path),
          line: test['line'] as int,
          name: test['name'] as String,
        ));
      case 'done':
        done = event['success'] == true;
        if (!done) throw const FormatException('Test run failed');
    }
  }
  if (!done || starts.isNotEmpty || results.isEmpty) {
    throw const FormatException('Incomplete or empty test run');
  }
  return results;
}

Set<String> referenceResults(String log) {
  final text = log.replaceAll('\r\n', '\n').trimRight();
  final pattern = RegExp(r'^test_\w+ \(([\w.]+)\) \.\.\. ', multiLine: true);
  final entries = pattern.allMatches(text).toList();
  final keys = <String>{};
  for (final (i, entry) in entries.indexed) {
    final end = i + 1 == entries.length
        ? text.lastIndexOf('\n----')
        : entries[i + 1].start;
    final id = entry[1]!;
    if (end < entry.end ||
        text.substring(entry.end, end).trimRight().split('\n').last != 'ok' ||
        !keys.add(id))
      throw FormatException('Invalid reference outcome for $id');
  }
  if (keys.isEmpty ||
      !text.endsWith('\n\nOK') ||
      !text.contains('\nRan ${keys.length} tests in ')) {
    throw const FormatException('Missing complete reference summary');
  }
  return keys;
}

// Generated tests must run every expected variant. A single passing
// iteration would otherwise cover multiple checkout and browser scenarios.
Iterable<String> variants(String title) sync* {
  if (!title.contains(r'$')) {
    yield title;
    return;
  }
  final (String variable, Iterable<String> values) = switch (title) {
    r'phase $phase · empty project' => (
      r'$phase',
      List.generate(100, (i) => '${i + 101}'),
    ),
    r'$name preserves both checkouts on completion and cancellation' => (
      r'$name',
      ['alpha', 'beta'],
    ),
    r'$name exports every original case and checks its example' => (
      r'$name',
      [
        'proof_development',
        'proof_architecture',
        'proof_delivery',
        'proof_operations',
        'proof_quality',
      ],
    ),
    r'block changes to $change even after successful tests' => (
      r'$change',
      ['index', 'head', 'source', 'untracked'],
    ),
    r'$status stops subsequent steps' => (
      r'$status',
      ['failed', 'timeout', 'cancelled', 'blocked'],
    ),
    _ when title.startsWith(r'real $browser ') => (
      r'$browser',
      ['chromium', 'firefox', 'webkit'],
    ),
    _ => throw FormatException('Unspecified generated cases for $title'),
  };
  for (final value in values) {
    yield title.replaceFirst(variable, value);
  }
}

List<int> matchTests(
  List<Execution> events,
  String path,
  int line,
  String title,
) => [
  for (final name in variants(title))
    events
        .singleWhere(
          (e) =>
              e.path.endsWith('/$path') &&
              e.line == line &&
              (e.name == name || e.name.endsWith(' $name')),
          orElse: () =>
              throw FormatException('Missing $path at $line for $name'),
        )
        .id,
];

int sourceLine(String source, String title) {
  final declaration = RegExp(
    r'''^[ \t]*(?:test|testWidgets|browserCase)\(\s*(['"])([^\n]+?)\1\s*,''',
    multiLine: true,
  );
  final offset = declaration
      .allMatches(source)
      .singleWhere(
        (m) => m[2] == title,
        orElse: () => throw FormatException('No declaration for $title'),
      )
      .start;
  return 1 + '\n'.allMatches(source.substring(0, offset)).length;
}

Map<String, int> pythonLines(String path) {
  final lines = File(path).readAsLinesSync();
  final pattern = RegExp(r'^(?:class (\w+)|    (?:async )?def (test_\w+)\()');
  String? owner;
  final result = <String, int>{};
  for (final (i, line) in lines.indexed) {
    final match = pattern.firstMatch(line);
    if (match == null) continue;
    if (match[1] != null) {
      owner = match[1];
    } else {
      result['$owner.${match[2]}'] = i + 1;
    }
  }
  return result;
}

String compare(Directory input) {
  File report(String name) => File(p.join(input.path, name));
  final revision = report('head').readAsStringSync().trim();
  if (!RegExp(r'^[a-f0-9]{40}$').hasMatch(revision) ||
      Process.runSync('git', ['rev-parse', 'HEAD']).stdout.toString().trim() !=
          revision ||
      Process.runSync('git', [
            'diff',
            '--quiet',
            'HEAD',
            '--',
            '.',
            ':(exclude)docs/contracts/test-cases.tsv',
          ]).exitCode !=
          0) {
    throw StateError(
      'Check out the tested revision. Only the case index can differ.',
    );
  }
  const repo = 'https://github.com/jonasermert/SoftwareFactory/blob';
  String link(String path, int line, String label) =>
      '[${label.replaceAll('|', r'\|')}]($repo/$revision/$path#L$line)';
  final runs = <String, List<Execution>>{};
  List<Execution> run(String name) => runs.putIfAbsent(
    name,
    () => readRun(report('$name.jsonl').readAsLinesSync()),
  );
  final reference = referenceResults(report('legacy.log').readAsStringSync());
  final cases = File('docs/contracts/test-cases.tsv').readAsLinesSync().skip(1);
  final sources = <String, String>{};
  final methods = <String, Map<String, int>>{};
  final result = StringBuffer();
  String? section;
  for (final row in cases) {
    final [file, method, suite, title, integration] = row.split('\t');
    if (!RegExp(r'^tests/test_\w+\.py$').hasMatch(file) ||
        !RegExp(r'^(?:tools|(?:packages|extensions)/\w+)/test/\w+_test\.dart$')
            .hasMatch(suite)) {
      throw FormatException('Unknown test path in $row');
    }
    final module = p.basenameWithoutExtension(file);
    if (!reference.remove('$module.$method'))
      throw FormatException('Missing $method');
    final from = methods.putIfAbsent(file, () => pythonLines(file))[method]!;
    final to = sourceLine(
      sources.putIfAbsent(suite, () => File(suite).readAsStringSync()),
      title,
    );
    final batch = switch (p.basename(suite)) {
      'web_dependency_test.dart' => 'web',
      'route_matrix_test.dart' => 'routes',
      _ when suite.startsWith('packages/factory_browser/') => 'browsers',
      _ when suite.startsWith('tools/') => 'tools',
      _ => suite.split('/')[1],
    };
    final ids = matchTests(run(batch), suite, to, title);
    if (section != file) {
      section = file;
      result.writeln(
        '\n## $module\n\n| Reference inputs and expectations | Dart assertion | Python | Dart run and test IDs |\n| --- | --- | --- | --- |',
      );
    }
    final extra = integration == '-'
        ? ''
        : ' · ${link(integration, 1, 'integration')}';
    result.writeln(
      '| ${link(file, from, method)} | ${link(suite, to, title)}$extra | OK | Pass · $batch · ${ids.join(', ')} |',
    );
  }
  if (reference.isNotEmpty) throw StateError('Unindexed Python results');
  result.writeln(
    '\n## Browser comparisons\n\n| Input and expected behavior | Reference ID | Shelf ID |\n| --- | --- | --- |',
  );
  final titles = jsonDecode(
    File('docs/contracts/browsers.json').readAsStringSync(),
  ) as Map;
  const root = 'packages/factory_browser/test';
  final parts = {
    for (final f in Directory('$root/reference').listSync().whereType<File>())
      if (f.path.endsWith('.dart'))
        p.posix.join(root, 'reference', p.basename(f.path)): f
            .readAsStringSync(),
  };
  final seen = <String>{};
  for (final section in titles.keys) {
    for (final String title in titles[section]) {
      final name = 'Reference dashboard $section $title';
      if (!seen.add(name)) throw FormatException('Duplicate $name');
      final part = parts.entries.singleWhere((e) => e.value.contains(title));
      final line = sourceLine(part.value, title);
      int id(String batch) => run(batch)
          .singleWhere(
            (e) =>
                e.name == name &&
                e.path.endsWith('/$root/reference_contracts_test.dart'),
          )
          .id;
      result.writeln(
        '| ${link(part.key, line, '$section · $title')} | Pass · ${id('reference')} | Pass · ${id('shelf')} |',
      );
    }
  }
  for (final label in ['reference', 'shelf']) {
    if (run(label).length != seen.length)
      throw FormatException('Extra tests in $label');
  }
  return result.toString();
}

void main(List<String> args) {
  if (args.length != 1)
    throw ArgumentError('Expected directory of local test reports');
  stdout.write(compare(Directory(args.single)));
}
