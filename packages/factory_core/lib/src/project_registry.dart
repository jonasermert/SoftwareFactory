import 'package:yaml/yaml.dart';

const _kinds = {
  'warp-factory',
  'flutter-package',
  'flutter-app',
  'dart-package',
  'dart-app',
};

bool _matches(String pattern, String value) {
  final match = RegExp(pattern).matchAsPrefix(value);
  return match != null && match.end == value.length;
}

Object? _plain(Object? value) {
  if (value is Map) {
    return <String, Object?>{
      for (final entry in value.entries)
        entry.key as String: _plain(entry.value),
    };
  }
  if (value is List) return value.map(_plain).toList();
  return value;
}

/// Parses the existing project catalog without executing project code.
Map<String, Map<String, Object?>> parseProjectRegistry(String source) {
  final document = loadYaml(source);
  if (document is! Map) throw const FormatException('Expected project mapping');
  final seen = <String>{};
  final result = <String, Map<String, Object?>>{};
  for (final entry in document.entries) {
    final key = entry.key;
    final value = entry.value;
    if (key is! String || value is! Map) {
      throw const FormatException('Invalid project entry');
    }
    final repo = value['repository'];
    if (!_matches(r'[a-z0-9][a-z0-9-]*', key) ||
        repo is! String ||
        !_matches(
          r'[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[a-zA-Z0-9][a-zA-Z0-9._-]*',
          repo,
        )) {
      throw FormatException('Inadmissible target for $key');
    }
    if (!seen.add(repo.toLowerCase()) || !_kinds.contains(value['type'])) {
      throw FormatException('Dual target or unknown type for $key');
    }
    for (final field in ['scope', 'name']) {
      final item = value[field];
      if (item is! String || item.isEmpty) {
        throw FormatException('Incomplete profile for $key');
      }
    }
    if (value.containsKey('directory')) {
      final directory = value['directory'];
      if (directory is! String ||
          !_matches(r'[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*', directory)) {
        throw FormatException('Invalid package folder for $key');
      }
    }
    result[key] = _plain(value) as Map<String, Object?>;
  }
  return result;
}
