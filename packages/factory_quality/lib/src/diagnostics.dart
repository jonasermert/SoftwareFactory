part of '../factory_quality.dart';

const _rules = [
  (
    "overflowed by|renderflex|renderbox was not laid",
    "Layout",
    "Check the size limits of the widget and test it with narrow window width.",
  ),
  (
    "timeout|timed out|pumpandsettle timed",
    "Time-out",
    "Check open futures, timers and ongoing animations before the next pumpAndSettle.",
  ),
  (
    "null check operator|type 'null'|unexpected null",
    "Zero value",
    "Check when the value is initialized and which case the test data covers.",
  ),
  (
    "couldn't resolve|target of uri|uri_does_not_exist|version solving failed|package_config",
    "Dependency",
    "Check import and pubspec.yaml. Update dependencies with flutter pub get as needed.",
  ),
  (
    "expected:|testfailure|failed assertion|does not match",
    "Expectations injured",
    "Compare Shall and Is. Check the test data first, and then the calculation in the application code.",
  ),
  (
    "error:|compilation failed|undefined_|syntax",
    "Compilation",
    "Fix the first error and rerun flutter analyze.",
  ),
];

String redactConsole(String raw) => raw
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll(RegExp(r'\x1b\[[0-9;?]*[a-zA-Z]'), '')
    .replaceAllMapped(
      RegExp(
        r'(bearer\s+|(?:password|token|secret|api_key)\s*[:=]\s*)\S+',
        caseSensitive: false,
      ),
      (m) => '${m[1]}***',
    )
    .replaceAll(
      RegExp(r'(?:gh[pousr]_|github_pat_)[a-zA-Z0-9_]+|sk-ant-[a-zA-Z0-9_-]+'),
      '***',
    );

List<Json> versionChanges(String text) {
  final data = jsonDecode(text);
  final results = <Json>[];
  for (final entry in data['packages'] as List) {
    final name = entry['package'];
    if (name is! String || !RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(name))
      throw const FormatException('Invalid package');
    final fields = <String, dynamic>{};
    for (final key in ['current', 'resolvable', 'latest']) {
      final value = entry[key]?['version'];
      if (value != null && (value is! String || value.length > 100))
        throw const FormatException('Invalid version');
      fields[key] = value;
    }
    if ((fields['current'] ?? '') != '' &&
        (fields['latest'] ?? '') != '' &&
        fields['current'] != fields['latest']) {
      results.add({
        'name': name,
        'direct': ['direct', 'dev'].contains(entry['kind']),
        ...fields,
      });
    }
  }
  return results..sort(
    (a, b) => a['direct'] == b['direct']
        ? a['name'].compareTo(b['name'])
        : a['direct']
        ? -1
        : 1,
  );
}

final diagnosticLevel = RegExp(
  r'^\s*(error|warning|info)\s+[-•]',
  multiLine: true,
  caseSensitive: false,
);
final _header = RegExp(
  r'^\d+:\d+(?::\d+)? [+]\d+(?: [~-]\d+)*: (.{1,1500}) \[E\]$',
  multiLine: true,
);
final _location = RegExp(
  r'(?:^|[ (])((?:test|integration_test|lib)/[\p{L}\p{N}_ ./+-]{1,400}?\.dart)(?::| +)(\d{1,7})(?::(\d{1,7}))?\b',
  unicode: true,
);
bool _validSource(String path) =>
    RegExp(
      r'^(?:lib|test|integration_test)/[\p{L}\p{N}_ ./+-]{1,400}\.dart$',
      unicode: true,
    ).hasMatch(path) &&
    path
        .split('/')
        .every(
          (part) =>
              part.isNotEmpty && !part.endsWith('.') && !part.endsWith(' '),
        );

File diagnosticFile(Directory package, String relative) {
  if (!_validSource(relative)) throw const FormatException('Invalid source');
  final root = package.resolveSymbolicLinksSync();
  final file = File(p.joinAll([root, ...relative.split('/')]));
  if (!file.existsSync() ||
      !p.isWithin(root, file.path) ||
      file.resolveSymbolicLinksSync() != file.path)
    throw const FormatException('Changed source');
  return file;
}

List<String> targetArgs(Directory package, Json target) {
  final file = target['file'], name = target['name'];
  if (file is! String ||
      !file.startsWith('test/') ||
      !file.endsWith('_test.dart') ||
      name is! String ||
      !_validName(name))
    throw const FormatException('Invalid target');
  diagnosticFile(package, file);
  return ['--name=^${RegExp.escape(name)}\$', file];
}

bool _validName(String name) =>
    name.isNotEmpty &&
    name.runes.length <= 500 &&
    !RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true).hasMatch(name) &&
    !name.contains('***') &&
    !name.startsWith('loading ');

List<Json> parseFindings(Json row, String output, String package) {
  if (!['failed', 'timeout', 'error'].contains(row['status']) ||
      !['test', 'analyze'].contains(row['mode']))
    return [];
  final analyze = row['mode'] == 'analyze';
  final root =
      (row['directory'] as String)
          .replaceAll('\\', '/')
          .replaceFirst(RegExp(r'/+$'), '') +
      '/';
  String local(String value) {
    var line = value.replaceAll('\\', '/');
    if (line.contains('file:///')) {
      try {
        line = Uri.decodeComponent(line);
      } on FormatException {
        return '';
      }
      line = line.replaceAll(root.contains(':') ? 'file:///' : 'file://', '');
    }
    return line.replaceAll(root, '').replaceAll('package:$package/', 'lib/');
  }

  final blocks = <(String, String)>[];
  if (analyze) {
    for (final line in const LineSplitter().convert(output)) {
      if (diagnosticLevel.hasMatch(line)) blocks.add(('', line));
    }
  } else {
    final matches = _header.allMatches(output).toList();
    for (final (i, match) in matches.indexed) {
      final end = i + 1 < matches.length ? matches[i + 1].start : output.length;
      blocks.add((
        match[1]!,
        output.substring(match.end, end).split('\nFailing tests:').first,
      ));
    }
  }
  if (blocks.isEmpty) blocks.add(('', output));
  final findings = <Json>[];
  for (final (initial, block) in blocks.take(30)) {
    final points = <(String, int, int)>{};
    for (final line in const LineSplitter().convert(block)) {
      for (final match in _location.allMatches(local(line))) {
        final file = match[1]!,
            lineNumber = int.parse(match[2]!),
            column = int.parse(match[3] ?? '1');
        if (_validSource(file) && lineNumber > 0 && column > 0)
          points.add((file, lineNumber, column));
      }
      if (points.length >= 5) break;
    }
    final text = row['status'] == 'timeout' ? 'timeout' : block;
    final rule = _rules.firstWhereOrNull(
      (item) => RegExp(item.$1, caseSensitive: false).hasMatch(text),
    );
    var title = initial;
    String? file;
    if (title.isNotEmpty) {
      const marker = '_test.dart: ';
      final index = title.indexOf(marker);
      if (index >= 0) {
        file = local(title.substring(0, index) + '_test.dart');
        title = title.substring(index + marker.length);
      } else {
        final tests = points
            .map((e) => e.$1)
            .where((s) => s.endsWith('_test.dart'))
            .toSet();
        if (tests.length == 1) file = tests.single;
      }
    }
    findings.add({
      'category': rule?.$2 ?? (analyze ? 'Dart analysis' : 'Cause open'),
      'hint':
          rule?.$3 ??
          (analyze
              ? 'Check the diagnostic code and location with flutter analyze.'
              : 'Check the first error message in the log and the local Flutter installation.'),
      'locations': [
        for (final (path, line, column) in points.take(5))
          {'file': path, 'line': line, 'column': column},
      ],
      'title': title.isNotEmpty
          ? title
          : String.fromCharCodes(
              block.trim().split('\n').first.runes.take(200),
            ),
      if (file != null &&
          _validSource(file) &&
          file.startsWith('test/') &&
          _validName(title))
        'target': {'file': file, 'name': title},
    });
  }
  return findings;
}

Json? diagnoseCheck(
  List<Json> history,
  String? selected,
  String? output,
  String package,
) {
  if (output == null) return null;
  for (final (i, row) in history.indexed) {
    if (selected != null && selected.isNotEmpty && row['id'] != selected)
      continue;
    final issues = parseFindings(row, output, package);
    if (issues.isEmpty) return null;
    final result = <String, dynamic>{'id': row['id'], 'findings': issues};
    for (final old in history.skip(i + 1)) {
      if (old['status'] == 'passed' &&
          old['mode'] == row['mode'] &&
          const DeepCollectionEquality().equals(old['target'], row['target']) &&
          old['directory'] == row['directory']) {
        result['baseline'] = {
          for (final k in ['id', 'commit', 'branch', 'changes', 'seconds'])
            k: old[k],
          'delta': double.parse(
            (row['seconds'] - old['seconds']).toStringAsFixed(2),
          ),
        };
        break;
      }
    }
    return result;
  }
  return null;
}

class CoverageMeasurement {
  CoverageMeasurement(this.directory)
    : before = _stamp(_coverageFile(directory));
  final Directory directory;
  final String? before;
  Json measure() {
    final file = _coverageFile(directory);
    if (!file.existsSync() || before == _stamp(file))
      throw const FormatException('No fresh LCOV report');
    return coverageSummary(file.readAsStringSync(), 0);
  }
}
