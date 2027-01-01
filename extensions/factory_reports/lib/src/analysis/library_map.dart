part of '../../lab.dart';

// Tokenize comments and complete strings before matching directive names.
// Do not treat quoted examples in Dart source as dependencies.
final _directiveToken = RegExp(
  r'//[^\n]*|/\*.*?\*/|""".*?"""' +
      r"|'''.*?'''" +
      r'''|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[A-Za-z_][\p{L}\p{N}_]*|[^\s]''',
  dotAll: true,
  unicode: true,
);

_Map _resolveDirective(
  String path,
  List<String> parts,
  Set<String> flags,
  _Map packages,
) {
  String uri(String token) {
    _check(
      token.length >= 3 &&
          ["'", '"'].contains(token[0]) &&
          token[0] == token[token.length - 1] &&
          !token.contains(r'$'),
    );
    return token.substring(1, token.length - 1);
  }

  _check(parts.isNotEmpty);
  var selected = uri(parts.first), i = 1;
  String? alias;
  Set<String>? show;
  final hide = <String>{};
  var chosen = false;
  while (i < parts.length) {
    final key = parts[i++];
    switch (key) {
      case 'if':
        final end = parts.indexOf(')', i);
        _check(end >= i && end + 1 < parts.length && parts[i] == '(');
        final alternate = uri(parts[end + 1]);
        if (!chosen && flags.contains(parts.sublist(i + 1, end).join())) {
          selected = alternate;
          chosen = true;
        }
        i = end + 2;
      case 'as':
        _check(i < parts.length);
        alias = parts[i++];
      case 'show' || 'hide':
        final names = <String>{};
        while (i < parts.length && !['show', 'hide'].contains(parts[i])) {
          if (parts[i] != ',') names.add(parts[i]);
          i++;
        }
        if (key == 'hide') {
          hide.addAll(names);
        } else {
          show = show?.intersection(names) ?? names;
        }
      case 'deferred':
        break;
      default:
        throw const FormatException('unsupported directive');
    }
  }
  if (selected.startsWith('package:')) {
    final segments = selected.substring(8).split('/');
    if (packages.containsKey(segments.first)) {
      selected = p.posix.normalize(
        p.posix.join(packages[segments.first], segments.skip(1).join('/')),
      );
    }
  } else if (!selected.contains(':')) {
    selected = p.posix.normalize(p.posix.join(p.posix.dirname(path), selected));
  }
  return {
    'target': selected,
    'alias': alias,
    'show': show?.difference(hide).sorted(),
    'hide': hide.sorted(),
  };
}

_Map libraryMap(_Map data) {
  final _Map files = data['files'],
      packages = data['packages'] ?? <String, dynamic>{};
  final flags = _strings(data['flags'] ?? []).toSet();
  final edges = <_Map>[], failed = <String>[], unresolved = <String>{};
  for (final path in files.keys.sorted()) {
    final source = files[path];
    if (source is! String) {
      failed.add(path);
      continue;
    }
    final tokens = _directiveToken
        .allMatches(source)
        .where((m) => !m[0]!.startsWith('//') && !m[0]!.startsWith('/*'))
        .toList();
    final rows = <_Map>[];
    try {
      var i = 0, line = 1, start = 0;
      while (i < tokens.length) {
        final token = tokens[i++], kind = token[0]!;
        if (!['import', 'export', 'part'].contains(kind) ||
            i == tokens.length ||
            tokens[i][0] == 'of')
          continue;
        final parts = <String>[];
        while (i < tokens.length && tokens[i][0] != ';')
          parts.add(tokens[i++][0]!);
        _check(i < tokens.length, 'missing semicolon');
        i++;
        line += '\n'.allMatches(source.substring(start, token.start)).length;
        start = token.start;
        rows.add({
          'source': path,
          'kind': kind,
          'line': line,
          ..._resolveDirective(path, parts, flags, packages),
        });
      }
    } on FormatException {
      failed.add(path);
      continue;
    }
    for (final row in rows) {
      final String target = row['target'];
      if (!files.containsKey(target) && !target.startsWith('dart:'))
        unresolved.add(target);
      edges.add(row);
    }
  }
  final report = <String, dynamic>{
    'edges': edges,
    'failed': failed,
    'unresolved': unresolved.sorted(),
  };
  if (data.containsKey('analyzer')) {
    final actual = {
      for (final row in edges)
        (row['source'] as String, row['target'] as String),
    };
    final expected = {
      for (final [String a, String b] in data['analyzer']) (a, b),
    };
    List<List<String>> ordered(Set<(String, String)> pairs) => [
      for (final (a, b) in pairs) [a, b],
    ]..sort(_lexical);
    report['analyzerOnly'] = ordered(expected.difference(actual));
    report['staticOnly'] = ordered(actual.difference(expected));
  }
  return report;
}
