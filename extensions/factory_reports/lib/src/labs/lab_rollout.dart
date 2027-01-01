part of '../../lab.dart';

int _nextNumber(dynamic value) {
  final int next;
  if (value is _Map) {
    next = value['next'];
    final used = (value['used'] as List).cast<int>();
    _check(next > (used.isEmpty ? 0 : used.reduce(max)));
  } else {
    next = (value as int) + 1;
  }
  _check(next > 0);
  return next;
}

dynamic _rollout(int phase, _Map a) {
  switch (phase) {
    case 441:
      final seen = <(String, String, String)>{}, profiles = [];
      for (final [String name, String entry, String arch, List flags]
          in a['variants'] as List) {
        final modes = flags.toSet().intersection({
          '--debug',
          '--profile',
          '--release',
        });
        _check(
          seen.add((name, entry, arch)) &&
              modes.length <= 1 &&
              name.isNotEmpty &&
              arch.isNotEmpty &&
              entry.endsWith('.dart') &&
              !entry.startsWith('/') &&
              !entry.split('/').contains('..') &&
              !entry.contains('\\'),
        );
        profiles.add({
          'flavor': name,
          'entry': entry,
          'arch': arch,
          'flags': flags,
        });
      }
      return {'project': a['project'], 'profiles': profiles};
    case 442:
      _check(RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(a['semver']));
      return {
        'name': a['semver'],
        'versionCode': _nextNumber(a['android']),
        'CFBundleVersion': _nextNumber(a['apple']).toString(),
      };
    case 443:
      return {
        'base': a['base'],
        'rollback': a['fallback'],
        'unapproved': _diff(a['patches'], a['allowed']),
      };
    case 444:
      return {
        for (final e in _entries(a['needs']))
          e.key: [
            for (final host in _entries(a['hosts']))
              if (host.value[2] == true &&
                  _equal.equals(e.value, [host.value[0], host.value[1]]))
                host.key,
          ],
      };
    case 445:
      final parts = <String>[
        a['project'],
        a['version'],
        a['target'],
        a['commit'],
      ];
      _check(parts.every(RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]*$').hasMatch));
      return parts.join('/');
    case 446:
      final _Map x = a['old'], y = a['new'];
      return {
        for (final k in {...x.keys, ...y.keys}.sorted())
          k: (y[k] ?? 0) - (x[k] ?? 0),
      };
    case 447:
      final _Map approved = a['approved'], actual = a['actual'];
      bool valid(String k) => _present(approved[k]) && actual[k] == approved[k];
      return {
        'expires': a['expires'],
        'instructions': a['instructions'],
        'files': {for (final k in approved.keys.where(valid)) k: approved[k]},
        'blocked': approved.keys.whereNot(valid).toList(),
      };
    case 448:
      final out = <String, List>{};
      for (final r in a['rows']) {
        if (r[0] == a['build']) (out[r[1]] ??= []).add(r[2]);
      }
      return out;
    case 449:
      final num hours = a['hours'], threshold = a['threshold'];
      _check(hours >= 0 && threshold >= 0 && threshold <= 1);
      final out = [];
      for (final [group, num duration, int errors, int total]
          in a['groups'] as List) {
        _check(errors >= 0 && errors <= total && duration >= 0);
        final status = total > 0 && errors / total >= threshold
            ? 'stop'
            : total == 0 || duration < hours
            ? 'wait'
            : 'next';
        out.add([group, status]);
        if (status != 'next') break;
      }
      return out;
    case 450:
      final _Map platforms = a['platforms'];
      final artifacts = platforms.values.any(
        (row) => row.containsKey('artifacts'),
      );
      final result = <String, dynamic>{};
      for (final e in platforms.entries) {
        final row = e.value;
        final missing = [
          for (final k in ['owner', 'proof', 'risk', 'rollback'])
            if (!_present(row[k])) k,
        ];
        final approved = artifacts ? _ordered(row['approved'] ?? []) : [];
        _check(approved.every((k) => (row['artifacts'] ?? []).contains(k)));
        result[e.key] = {
          'missing': missing,
          'decision': null,
          if (artifacts) 'eligible': missing.isEmpty ? approved : [],
        };
      }
      return result;
    default:
      throw const FormatException();
  }
}
