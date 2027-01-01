part of '../../factory_reports.dart';

const _profiles = ['wayland', 'x11', 'macos'];
const _sessionFields = [
  'portal',
  'reopen',
  'focus',
  'shortcut',
  'unicodeDrop',
  'resume',
];

String desktopProfile(Map<String, String> environment, String system) {
  if (system == 'Darwin') return 'macos';
  if (system == 'Linux') {
    final kind = environment['XDG_SESSION_TYPE']?.toLowerCase();
    if (kind == 'wayland' && (environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty)
      return 'wayland';
    if (kind == 'x11' && (environment['DISPLAY'] ?? '').isNotEmpty)
      return 'x11';
  }
  throw const FormatException('Unsupported or missing desktop session');
}

void _validateDesktop(String kind, String commit, String hash) {
  if (!_profiles.contains(kind) ||
      !RegExp(r'^[a-f0-9]{40}$').hasMatch(commit) ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
    throw const FormatException('Check desktop, revision and fixture hash');
  }
}

_Map desktopObservation({
  required String profile,
  required String name,
  required String original,
  required String current,
  required _Map plan,
}) {
  final String commit = plan['commit'];
  _validateDesktop(profile, commit, original);
  final checks = <String, bool?>{
    for (final key in _sessionFields) key: plan[key] as bool?,
    'cancelUnchanged': current == original,
  };
  if (checks['unicodeDrop'] == true) {
    final actual = plan['droppedName'];
    checks['unicodeDrop'] =
        name.runes.any((r) => r > 127) &&
        actual is String &&
        unicode.nfc(actual) == unicode.nfc(name);
  }
  return {
    'desktop': profile,
    'commit': commit,
    'fixture': original,
    'checks': checks,
  };
}

_Map compareDesktopObservations(List<_Map> reports) {
  if (reports.isEmpty) throw const FormatException('No reports');
  final rows = <String, _Map>{};
  for (final row in reports) {
    final String profile = row['desktop'];
    _validateDesktop(profile, row['commit'], row['fixture']);
    if (row['commit'] != reports.first['commit'] ||
        row['fixture'] != reports.first['fixture'] ||
        rows.containsKey(profile)) {
      throw const FormatException('Incompatible observations');
    }
    rows[profile] = row['checks'];
  }
  final table = <String, Map<String, bool?>>{
    for (final key in [..._sessionFields, 'cancelUnchanged'])
      key: {
        for (final profile in _profiles) profile: rows[profile]?[key] as bool?,
      },
  };
  return {
    'table': table,
    'missing': _profiles.whereNot(rows.containsKey).sorted(),
    'differ': [
      for (final entry in table.entries)
        if (entry.value['wayland'] != null &&
            entry.value['x11'] != null &&
            entry.value['wayland'] != entry.value['x11'])
          entry.key,
    ],
    'release': null,
  };
}
