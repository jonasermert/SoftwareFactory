import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:path/path.dart' as p;

typedef _Row = Map<String, dynamic>;

/// Keep package names and resolution kinds only. Paths and remote URLs are private.
List<_Row> packageDependencies(_Row spec, _Row lock) {
  final direct = {
    ...?spec['dependencies'] as Map?,
    ...?spec['dev_dependencies'] as Map?,
  };
  final Map overrides = spec['dependency_overrides'] ?? {},
      packages = lock['packages'] ?? {};
  final names = {
    ...direct.keys,
    ...overrides.keys,
    ...packages.keys,
  }.cast<String>().sorted();
  const sources = ['git', 'path', 'sdk', 'hosted'];
  return names.map((key) {
    final value = overrides.containsKey(key) ? overrides[key] : direct[key];
    var source = packages[key]?['source'] ?? 'hosted';
    if (value is Map)
      source = sources.firstWhereOrNull(value.containsKey) ?? source;
    return <String, dynamic>{
      'package': key,
      'source': sources.contains(source) ? source : 'unknown',
      'override': overrides.containsKey(key),
      'direct': direct.containsKey(key),
    };
  }).toList();
}

List<_Row> packageLinks(_Row projects) {
  final names = <String, List<String>>{};
  for (final project in projects.entries) {
    (names[project.value['name']] ??= []).add(project.key);
  }
  final result = <_Row>[];
  for (final project in projects.entries) {
    for (final edge in project.value['edges']) {
      final candidates = names[edge['package']] ?? [];
      result.add({
        ...edge as Map<String, dynamic>,
        'consumer': project.key,
        'provider': candidates.singleOrNull,
        'conflict': candidates.length > 1,
      });
    }
  }
  return result;
}

/// Conservative textual inventory used by schema 2. Flag declarations
/// outside the supported subset for manual review.
Map<String, _Row> dartSymbols(
  Map<String, String> files,
  String entry,
  List<String> notes,
) {
  final export = RegExp(
    r'''^(?:export|part)\s+['"]([^'"]+)['"](?:\s+(show|hide)\s+([\w,\s]+))?;$''',
  );
  final declaration = RegExp(
    r'^(?:(?:abstract|final|base|sealed|interface) )*(?:class|enum|mixin|typedef|extension) (\w+)',
  );
  final method = RegExp(r'^(?:[\w<>,? ]+ )?(\w+(?:\.\w+)?)(?:<[^>]+>)?\s*\(');
  int count(String s, String needle) => needle.allMatches(s).length;
  final stack = <String>{};
  Map<String, _Row> visit(String path) {
    if (!files.containsKey(path) || !stack.add(path)) {
      notes.add('$path · Cycle or lack of export');
      return {};
    }
    final result = <String, _Row>{};
    var owner = '', buffer = '';
    int depth = 0, line = 0;
    final source = files[path]!.replaceAllMapped(
      RegExp(r'/\*.*?\*/', dotAll: true),
      (m) => '\n' * count(m[0]!, '\n'),
    );
    for (final (i, raw) in const LineSplitter().convert(source).indexed) {
      var value = raw.split('//').first.trim();
      if (value.isEmpty || value.startsWith('@')) continue;
      if (depth > (owner.isNotEmpty ? 1 : 0)) {
        depth += count(value, '{') - count(value, '}');
        if (depth <= 0) owner = '';
        continue;
      }
      // A multiline named parameter list can end with "});" or "}) {".
      // Consume it with its pending signature before closing the class.
      if (value.startsWith('}') && buffer.isEmpty) {
        if (depth > 0) depth--;
        if (depth == 0) owner = '';
        continue;
      }
      if (buffer.isEmpty) line = i + 1;
      buffer = '$buffer $value'.trim();
      if (count(buffer, '(') > count(buffer, ')') ||
          ![';', '{', '=>'].any(buffer.contains))
        continue;
      value = buffer;
      buffer = '';
      final directive = export.firstMatch(value);
      if (directive != null && !directive[1]!.contains(':')) {
        final child = p.posix.normalize(
          p.posix.join(p.posix.dirname(path), directive[1]!),
        );
        final names = RegExp(r'\w+')
            .allMatches(directive[3] ?? '')
            .map((m) => m[0])
            .toSet();
        for (final e in visit(child).entries) {
          if (directive[2] != null &&
              names.contains(e.key.split('.').first) !=
                  (directive[2] == 'show'))
            continue;
          if (result.containsKey(e.key) &&
              !const MapEquality().equals(result[e.key], e.value)) {
            notes.add('${e.key} · Ambiguous export');
          }
          result[e.key] = e.value;
        }
        continue;
      }
      if (['export ', 'part ', 'import ', 'library '].any(value.startsWith)) {
        if (value.startsWith('export '))
          notes.add('$path:$line · Checking export manually');
        continue;
      }
      depth += count(value, '{') - count(value, '}');
      if (depth < 0) depth = 0;
      final decl = declaration.firstMatch(value),
          call = method.firstMatch(value);
      String key, signature;
      if (decl != null) {
        key = decl[1]!;
        owner = depth == 0 ? '' : key;
        signature = value.split('{').first;
        if (value.contains('{') &&
            value
                .substring(value.indexOf('{') + 1)
                .replaceAll(RegExp(r'[ }]'), '')
                .isNotEmpty) {
          notes.add('$path:$line · Checking inline declarations');
        }
      } else if (call != null) {
        key = call[1]!;
        if (key.contains('._') || key.startsWith('_') || owner.startsWith('_'))
          continue;
        if (owner.isNotEmpty) key = '$owner.$key';
        signature = value
            .split('=>')
            .first
            .split(RegExp(r'\)\s*(?:async\s*)?\{'))
            .first;
        if (count(signature, '(') > count(signature, ')')) signature += ')';
      } else {
        if (!owner.startsWith('_'))
          notes.add('$path:$line · Check declaration');
        continue;
      }
      if (!key.startsWith('_')) {
        result[key] = {
          'path': path,
          'line': line,
          'signature': signature
              .replaceFirst(RegExp(r'[; {]+$'), '')
              .replaceAll(RegExp(r'\s+'), ' '),
        };
      }
    }
    stack.remove(path);
    return result;
  }

  return visit(entry);
}

List<_Row> compareSymbols(Map<String, _Row> before, Map<String, _Row> after) =>
    [
      for (final key in {...before.keys, ...after.keys}.sorted())
        if (before[key]?['signature'] != after[key]?['signature'])
          {
            'symbol': key,
            'status': !before.containsKey(key)
                ? 'Complemented'
                : !after.containsKey(key)
                ? 'Removed'
                : 'Check for signature',
            'base': before[key],
            'head': after[key],
          },
    ];
