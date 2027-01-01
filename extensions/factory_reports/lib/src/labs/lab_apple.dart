part of '../../lab.dart';

_Map appleTools(String developer, List sdks, _Map devices) {
  if (developer.isEmpty)
    return {'available': [], 'requires': 'macOS with Xcode'};
  return {
    'developer': developer,
    'sdks': [
      for (final s in sdks)
        if (s.contains('-sdk ')) s.split('-sdk ').last,
    ],
    'available': [
      for (final e in devices.entries)
        for (final device in e.value)
          if (device['isAvailable'] == true) [e.key, device['name']],
    ],
  };
}

_Map appleArchive(_Map info, List targets) {
  final _Map props = info['ApplicationProperties'];
  final detailed = targets.isNotEmpty && targets.first is _Map;
  return {
    'targets': detailed ? [for (final row in targets) row['name']] : targets,
    'metadata': {
      for (final k in [
        'CFBundleIdentifier',
        'CFBundleVersion',
        'CFBundleShortVersionString',
      ])
        if (props.containsKey(k)) k: props[k],
    },
    if (detailed)
      'versionIssues': [
        for (final row in targets)
          if (row['version'] == null ||
              row['version'] == '' ||
              row['version'] != props['CFBundleVersion'])
            row['name'],
      ],
  };
}

dynamic _apple(int phase, _Map a) {
  switch (phase) {
    case 341:
      final paths = _strings(a['paths']).map((s) => s.replaceAll('\\', '/'));
      final schemes = paths.where((s) => s.endsWith('.xcscheme'));
      bool shared(String path) => path.split('/').contains('xcshareddata');
      String stem(String path) => p.posix.basenameWithoutExtension(path);
      final local = schemes.whereNot(shared).map(stem).toList();
      return {
        'workspaces': paths.where((s) => s.endsWith('.xcworkspace')).toList(),
        'schemes': schemes.where(shared).map(stem).toList(),
        'targets': _ordered(a['targets']),
        if (local.isNotEmpty) 'localSchemes': local,
      };
    case 342:
      return appleTools(a['developer'] ?? '', a['sdks'], a['devices']);
    case 343:
      final found = {
        for (final m in RegExp(
          r'^  - ([^ (]+) [(]([^()]+)[)]',
          multiLine: true,
        ).allMatches(a['lock']))
          m[1]!: m[2]!,
      };
      return {
        for (final e in _entries(a['plugins']))
          if (found[e.key] != e.value) e.key: found[e.key],
      };
    case 344:
      final index = {
        for (final pin in a['pins']) pin['identity']: pin['state']['revision'],
      };
      return {
        for (final e in _entries(a['targets']))
          e.key: {for (final key in e.value) key: index[key]},
      };
    case 345:
      final _Map keys = a['keys'];
      bool missing(String variant, String cap) {
        _check(keys.containsKey(cap));
        return (a['plist'][variant]?[keys[cap]] ?? '').trim().isEmpty;
      }
      return {
        for (final e in _entries(a['variants']))
          e.key: [
            for (final cap in e.value)
              if (missing(e.key, cap)) cap,
          ],
      };
    case 346:
      return a['tests'].isEmpty
          ? {}
          : {
              'create': [a['device'], a['runtime']],
              'run': a['tests'],
              'cleanup': ['shutdown created UDID', 'delete created UDID'],
            };
    case 347:
      return appleArchive(a['info'], a['targets']);
    case 348:
      final _Map flags = a['entitlements'];
      final rw =
          flags['com.apple.security.files.user-selected.read-write'] == true;
      final read =
          rw ||
          flags['com.apple.security.files.user-selected.read-only'] == true;
      return [
        if (a['observed']['read'] != read) 'read',
        if (a['observed']['write'] != rw) 'write',
      ];
    case 349:
      const allowed = {
        'identifier',
        'team',
        'timestamp',
        'fingerprint',
        'algorithm',
      };
      final invalid = RegExp(
        r'[\p{C}\p{Zl}\p{Zp}]|[^\S ]|PRIVATE KEY|<plist',
        unicode: true,
      );
      return {
        for (final e in _entries(a['metadata']))
          if (allowed.contains(e.key) &&
              e.value is String &&
              e.value.runes.length <= 128 &&
              !invalid.hasMatch(e.value))
            e.key: e.value,
      };
    case 350:
      return [
        for (final key in ['simulator', 'iPhone', 'iPad', 'macOS'])
          if (a['build'] == null ||
              a['build'] == '' ||
              a['runs'][key] != a['build'])
            key,
      ];
    default:
      throw const FormatException();
  }
}
