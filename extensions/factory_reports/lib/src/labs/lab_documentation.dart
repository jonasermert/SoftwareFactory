part of '../../lab.dart';

bool _present(dynamic value) => switch (value) {
  null || false || 0 || '' => false,
  Map v => v.isNotEmpty,
  Iterable v => v.isNotEmpty,
  _ => true,
};
dynamic _documentation(int phase, _Map a) {
  switch (phase) {
    case 381:
      return _publicDocs(a['source']);
    case 382:
      final files = a['files'];
      final paths = _strings(files is _Map ? files['paths'] : files);
      final unresolved = files is _Map ? files['unresolved'] ?? {} : null;
      return {
        'usable':
            _present(a['required']) &&
            a['sdk'] == a['required'] &&
            a['exit_code'] is int &&
            a['exit_code'] == 0 &&
            paths.contains('doc/api/index.html') &&
            !_present(unresolved),
        'html': paths.where((f) => f.endsWith('.html')).length,
        if (files is _Map) 'unresolved': unresolved,
      };
    case 383:
      return packageSnippets(a['markdown']);
    case 384:
      return {
        'matched':
            _present(a['candidate']) &&
            a['candidate'] == a['resolved'] &&
            a['path'] == '..',
        'passed': a['exit_code'] == 0,
      };
    case 385:
      final groups = <String, List<String>>{};
      for (final row in a['items']) {
        if (![
          'internal',
          'intern',
          'private',
        ].contains(row[0].trim().toLowerCase()))
          (groups[row[0]] ??= []).add(row[1]);
      }
      return [
        "## ${a['version']}",
        for (final name in groups.keys.sorted()) ...[
          '### $name',
          for (final value in groups[name]!) '- $value',
        ],
      ].join('\n');
    case 386:
      final [major, minor, patch] = (a['current'] as String)
          .split('.')
          .map(int.parse)
          .toList();
      if (_present(a['removed']) || !_present(a['compatible']))
        return major != 0 ? '${major + 1}.0.0' : '0.${minor + 1}.0';
      return _present(a['added'])
          ? '$major.${minor + 1}.0'
          : '$major.$minor.${patch + 1}';
    case 387:
      final _Map files = a['files'];
      final blocked = _exclude(files.keys).toSet();
      final included = <String, int>{};
      for (final e in files.entries) {
        final path = e.key.replaceAll('\\', '/');
        _check(
          e.value is int && e.value >= 0 && !path.split('/').contains('..'),
        );
        if (!blocked.contains(e.key) &&
            !_strings(a['excluded']).any(path.startsWith))
          included[e.key] = e.value;
      }
      return {'bytes': included.values.sum, 'files': included};
    case 388:
      final _Map found = a['found'];
      return {
        for (final e in _entries(a['locked']))
          e.key: _present(found['${e.key}@${e.value}'])
              ? found['${e.key}@${e.value}']
              : null,
      };
    case 389:
      return publicationWarnings(a['output']);
    case 390:
      return {
        'version': a['version'],
        'missing': [
          for (final k in ['docs', 'example', 'license', 'checksum'])
            if (!_present(a['version']) || a['evidence'][k] != a['version']) k,
        ],
      };
    default:
      throw const FormatException();
  }
}

/// Extract only full tagged examples, preserving numbering in CLI findings.
Map<String, String> packageSnippets(String markdown) {
  final examples = RegExp(
    r'\x60{3}dart check\r?\n(.*?)\r?\n\x60{3}',
    dotAll: true,
  ).allMatches(markdown);
  return {
    for (final (i, m) in examples.indexed) 'snippet_${i + 1}.dart': m[1]!,
  };
}

List<List<Object>> publicationWarnings(String output) {
  return [
    for (final (i, line) in _lines(output).indexed)
      if (RegExp(
        '^(warning|error)',
        caseSensitive: false,
      ).hasMatch(line.trim()))
        [i + 1, line.trim()],
  ];
}
