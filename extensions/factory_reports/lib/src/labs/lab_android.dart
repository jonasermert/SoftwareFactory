part of '../../lab.dart';

_Map androidInventory(List<String> paths) {
  final files = paths.map((s) => s.replaceAll('\\', '/')).toList();
  const names = ['build.gradle', 'build.gradle.kts'];
  const suffixes = [
    '.gradle',
    '.gradle.kts',
    '.versions.toml',
    'gradle-wrapper.properties',
    'gradlew',
    'gradlew.bat',
  ];
  return {
    'modules': {
      for (final file in files)
        if (names.contains(p.posix.basename(file))) p.posix.dirname(file),
    }.sorted(),
    'configs': files.where((s) => suffixes.any(s.endsWith)).toList(),
  };
}

_Map _abis(dynamic files) {
  final _Map? expected = files is _Map ? files['expected'] : null;
  final paths = _strings(files is _Map ? files['paths'] : files);
  final out = <String, List<String>>{};
  for (final path in paths) {
    final parts = path.replaceAll('\\', '/').split('/');
    if (parts.contains('lib') && path.endsWith('.so')) {
      (out[parts[parts.indexOf('lib') + 1]] ??= []).add(path);
    } else if (parts.contains('assets')) {
      (out['assets'] ??= []).add(path);
    }
  }
  if (expected == null) return out;
  final missing = <String, List>{};
  for (final e in expected.entries) {
    final names = [
      for (final path in out[e.key] ?? <String>[])
        path.replaceAll('\\', '/').split('/').last,
    ];
    final absent = _diff(e.value, names);
    if (absent.isNotEmpty) missing[e.key] = absent;
  }
  return {'inventory': out, 'missing': missing};
}

_Map androidBundle(String file, dynamic result) {
  final code = result is _Map ? result['code'] : result;
  final valid = file.endsWith('.aab') && code is int && code == 0;
  return {
    'archive': file,
    'validated': valid,
    if (!valid && result is _Map) ...{
      'stage': 'bundletool validate',
      'reason': String.fromCharCodes(
        ((result['reason'] ?? 'Testing AAB') as String).runes.take(300),
      ),
    },
  };
}

dynamic _androidLab(int phase, _Map a) {
  switch (phase) {
    case 331:
      return androidInventory(_strings(a['files']));
    case 332:
      final _Map installed = a['installed'];
      return {
        for (final e in _entries(a['required']))
          if (!_equal.equals(installed[e.key], e.value))
            e.key: [e.value, installed[e.key]],
      };
    case 333:
      final tools = a['tools'];
      return _diff([
        "platform-tools",
        "platforms;android-${a['platform']}",
        if (tools is _Map && (tools['ndk'] ?? '').isNotEmpty)
          "ndk;${tools['ndk']}",
        "build-tools;${tools is _Map ? tools['build'] : tools}",
      ], a['installed']);
    case 334:
      return _manifestChanges(a['old'], a['newXml']);
    case 335:
      final out = [];
      for (final row in a['builds']) {
        _check(row.length == 3 || row.length == 4);
        out.add({
          'flavor': row[0],
          'entry': row[1],
          'file': row[2],
          'allowed': (a['approved'] as List).any(
            (pair) => _equal.equals(pair, [row[0], row[1]]),
          ),
          if (row.length == 4) 'applicationId': row[3],
        });
      }
      return out;
    case 336:
      return _abis(a['files']);
    case 337:
      return androidBundle(a['archive'], a['exit_code']);
    case 338:
      final old = a['old'], next = a['new'];
      return a['synthetic'] == true &&
              old.compareTo(next) < 0 &&
              a['approved'].contains(old) &&
              a['approved'].contains(next)
          ? [
              ['install', old],
              ['seed', 'synthetic'],
              ['update', next],
              ['verify', 'synthetic'],
            ]
          : [];
    case 339:
      return [
        for (final (i, s) in (a['states'] as List).indexed)
          if (['rotate', 'background', 'restart', 'resume'].contains(s))
            [i + 1, s, 'verify restored state'],
      ];
    case 340:
      return androidProofGaps(a['build'], a['proofs']);
    default:
      throw const FormatException();
  }
}

List<String> androidProofGaps(dynamic build, Map<String, dynamic> proofs) {
  if (build is _Map) {
    build = build['sha256'];
    _check(RegExp(r'^[0-9a-f]{64}$').hasMatch(build));
  }
  return [
    for (final k in ['variants', 'manifest', 'install', 'sha256'])
      if (build == null || build == '' || proofs[k] != build) k,
  ];
}
