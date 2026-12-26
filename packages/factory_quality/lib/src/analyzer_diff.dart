part of '../factory_quality.dart';

/// Analyzer offsets count UTF-16 code units. A boundary inside a surrogate
/// pair does not identify a valid source excerpt.
List<int> analyzerPosition(String text, int offset) {
  if (offset < 0 ||
      offset > text.length ||
      offset > 0 &&
          offset < text.length &&
          text.codeUnitAt(offset - 1) >> 10 == 0x36 &&
          text.codeUnitAt(offset) >> 10 == 0x37) {
    throw const FormatException('Invalid UTF-16 offset');
  }
  final prefix = text.substring(0, offset);
  return [
    '\n'.allMatches(prefix).length + 1,
    offset - prefix.lastIndexOf('\n'),
  ];
}

/// Resolve *names* inside the supplied export. Never consult the filesystem
/// for a path obtained from diagnostics.
String analyzerRelative(String file, String root) {
  List<String> parts(String s) => s
      .replaceAll('\\', '/')
      .split('/')
      .where((part) => part.isNotEmpty && part != '.')
      .toList();
  bool absolute(String s) => s.startsWith('/') || s.startsWith('\\');
  final name = parts(file), prefix = parts(root);
  if (name.isEmpty || name.contains('..') || file.contains('\x00'))
    throw const FormatException('Invalid diagnostic path');
  if (absolute(file) || name.first.contains(':')) {
    if (absolute(file) != absolute(root) ||
        name.length <= prefix.length ||
        !const ListEquality<String>().equals(
          name.sublist(0, prefix.length),
          prefix,
        )) {
      throw const FormatException('Path outside snapshot');
    }
    name.removeRange(0, prefix.length);
  }
  if (name.isEmpty || name.first.contains(':'))
    throw const FormatException('Invalid diagnostic path');
  return name.join('/');
}

typedef _DiagnosticKey = (String, String, String, String?, String);
typedef _Finding = Map<String, dynamic>;

Iterable<(_DiagnosticKey, _Finding)> _diagnostics(Map snapshot) sync* {
  if (snapshot['commit'] is! String ||
      (snapshot['commit'] as String).trim().isEmpty) {
    throw const FormatException('Missing commit');
  }
  for (final item in snapshot['diagnostics'] as List) {
    final location = item['location'];
    final name = analyzerRelative(location['file'], snapshot['root']);
    final String? source = snapshot['sources'][name];
    final first = location['range']['start'], last = location['range']['end'];
    final code = (item['code'] as String).toLowerCase();
    final severity = (item['severity'] as String).toLowerCase();
    if (!['error', 'warning', 'info'].contains(severity) || code.isEmpty)
      throw const FormatException('Invalid diagnostic');
    final List<int> start, end;
    String? excerpt;
    if (source != null) {
      start = analyzerPosition(source, first['offset']);
      end = analyzerPosition(source, last['offset']);
      if (last['offset'] < first['offset'])
        throw const FormatException('Reversed span');
      excerpt = source.substring(first['offset'], last['offset']);
    } else {
      start = [first['line'], first['column']];
      end = [last['line'], last['column']];
    }
    final String message = item['problemMessage'] ?? '';
    yield (
      (name, code, severity, excerpt, message),
      {
        'file': name,
        'code': code,
        'severity': severity,
        'start': start,
        'end': end,
        'generated': const [
          '.g.dart',
          '.freezed.dart',
          '.gr.dart',
        ].any(name.endsWith),
        'deprecated': code.startsWith('deprecated_'),
        'sourceMissing': source == null,
      },
    );
  }
}

/// Compare multisets. Moved diagnostics still match when their source text
/// and messages agree. Neither source text nor messages are exported.
Map<String, dynamic> compareAnalyzer(Map before, Map after) {
  final old = <_DiagnosticKey, int>{};
  for (final (key, _) in _diagnostics(before)) {
    old[key] = (old[key] ?? 0) + 1;
  }
  final Map changes = after['changedLines'] ?? {};
  final results = <_Finding>[];
  for (final (key, row) in _diagnostics(after)) {
    final available = old[key] ?? 0;
    if (available > 0) old[key] = available - 1;
    row['new'] = available == 0;
    row['inDiff'] = ((changes[key.$1] ?? []) as List).cast<int>().any(
      (n) => row['start'][0] <= n && n <= row['end'][0],
    );
    results.add(row);
  }
  const rank = {'error': 0, 'warning': 1, 'info': 2};
  mergeSort(
    results,
    compare: (a, b) {
      for (final field in ['generated', 'new', 'inDiff']) {
        if (a[field] != b[field])
          return a[field] == (field == 'generated') ? 1 : -1;
      }
      final severity = rank[a['severity']]! - rank[b['severity']]!;
      if (severity != 0) return severity;
      final path = (a['file'] as String).compareTo(b['file']);
      if (path != 0) return path;
      final List<int> left = a['start'], right = b['start'];
      final line = left.first.compareTo(right.first);
      return line != 0 ? line : left.last.compareTo(right.last);
    },
  );
  return {
    'base': before['commit'],
    'head': after['commit'],
    'findings': results,
    'generated': results.where((row) => row['generated']).length,
    'added': results.where((row) => row['new']).length,
    'removed': old.values.fold(0, (a, b) => a + b),
    'unavailable': ({
      for (final row in results)
        if (row['sourceMissing']) row['file'] as String,
    }.toList()..sort()),
  };
}
