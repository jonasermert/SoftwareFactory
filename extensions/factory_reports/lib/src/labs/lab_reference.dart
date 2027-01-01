part of '../../lab.dart';

_Map _measures(dynamic profile, List rows) {
  const keys = ['duration', 'manual', 'defects', 'cost'];
  _Map sample(dynamic name, bool detailed) {
    final selected = rows.where((r) => r[0] == name).toList();
    final medians = <String, dynamic>{}, missing = <String, int>{};
    for (final (i, k) in keys.indexed) {
      final values = <num>[
        for (final r in selected)
          if (r.length > i + 1 && r[i + 1] != null) r[i + 1],
      ];
      if (!detailed &&
          (selected.isEmpty || selected.any((r) => r.length <= i + 1)))
        break;
      if (!detailed) _check(values.length == selected.length);
      missing[k] = selected.length - values.length;
      medians[k] = values.isEmpty ? null : _middle(values);
    }
    return {
      'count': selected.length,
      'medians': medians,
      if (detailed) 'missing': missing,
    };
  }

  if (profile is _Map)
    return {for (final size in profile['sizes']) '$size': sample(size, true)};
  return sample(profile, false);
}

_Map _boardDecision(String day, int maxAge, String commit, _Map evidence) {
  final today = _date(day);
  _check(maxAge >= 0 && commit.isNotEmpty);
  bool fresh(String date) {
    final age = today.difference(_date(date)).inDays;
    return age >= 0 && age <= maxAge;
  }

  final blocks = <_Map>[], open = <int>[];
  for (final e in const {
    208: 'Projekt-Terminal absichern',
    211: 'Start projects from templates',
    ...labGroups,
  }.entries) {
    final start = e.key, stop = start == 208 ? 211 : start + 10;
    final _Map row = evidence['$start'] ?? {};
    final missing = [
      for (var n = start; n < stop; n++)
        if (!(row['phases'] ?? []).contains(n)) n,
    ];
    final issues = [
      for (final k in ['proof', 'project', 'author', 'reviewer', 'date'])
        if (row[k] is! String || row[k].trim().isEmpty) k,
      if (row['commit'] != commit) 'revision',
      if (_present(row['date']) && !fresh(row['date'])) 'stale',
      if (_fold(row['author']) == _fold(row['reviewer'])) 'independence',
      if (!_equal.equals(row['limits'], [])) 'limitations',
    ];
    if (issues.isNotEmpty || missing.isNotEmpty) open.add(start);
    blocks.add({
      'start': start,
      'theme': e.value,
      'issues': issues,
      'missing': missing,
      'evidence': row,
    });
  }
  final result = <String, dynamic>{
    'blocks': blocks,
    'open': open,
    'decision': null,
  };
  if (evidence.containsKey('review')) {
    final _Map choice = evidence['review'];
    final priorities = _strings(choice['priorities']);
    _check(
      choice['commit'] == commit &&
          (choice['actor'] as String).trim().isNotEmpty &&
          (choice['reason'] as String).trim().isNotEmpty &&
          priorities.isNotEmpty &&
          priorities.every((v) => v.trim().isNotEmpty) &&
          ['defer', 'stop', 'approve'].contains(choice['verdict']) &&
          fresh(choice['date']),
    );
    _check(open.isEmpty || choice['verdict'] != 'approve', 'Missing evidence.');
    result['recordedReview'] = {
      for (final k in [
        'commit',
        'actor',
        'date',
        'reason',
        'priorities',
        'verdict',
      ])
        k: choice[k],
    };
  }
  return result;
}

dynamic _reference(int phase, _Map a) {
  switch (phase) {
    case 491:
      return {
        for (final k in ['app', 'package', 'monorepo', 'desktop'])
          k: [
            for (final project in a['projects'])
              if (project[0] == k && a['approved'].contains(project[2]))
                project[1],
          ],
      };
    case 492:
      final _Map files = a['files'];
      return {
        'missing': [
          for (final k in a['required'])
            if ((files[k] ?? '').trim().isEmpty) k,
        ],
        'hashes': {
          for (final e in files.entries)
            e.key: sha256.convert(utf8.encode(e.value)).toString(),
        },
      };
    case 493:
      const stages = ['generate', 'implement', 'review', 'device'];
      final done = <String>[];
      if (a['approved'] == true &&
          _present(a['order']) &&
          _present(a['commit'])) {
        for (final event in a['events']) {
          if (event[0] == a['order'] &&
              event[1] == a['commit'] &&
              done.length < stages.length) {
            if (event[2] != stages[done.length] || event[3] != true) break;
            done.add(event[2]);
          }
        }
      }
      return {'done': done, 'pending': stages.skip(done.length).toList()};
    case 494:
      final api = a['api'], fallback = a['fallback'];
      final _Map proofs = a['proofs'];
      if (api is _Map) {
        final missing = <String, List>{};
        for (final consumer in a['consumers']) {
          final gaps = [
            for (final key in ['old', 'new'])
              if (!_present(api[key]) || proofs[consumer]?[api[key]] != true)
                key,
          ];
          if (gaps.isNotEmpty) missing[consumer] = gaps;
        }
        return {
          'unverified': missing,
          'rollback':
              _present(fallback) &&
              fallback == api['old'] &&
              fallback != api['new'],
        };
      }
      return {
        'unverified': [
          for (final k in a['consumers'])
            if (!proofs.containsKey(k) ||
                proofs[k][0] != api ||
                proofs[k][1] != true)
              k,
        ],
        'rollback': _present(fallback) && fallback != api,
      };
    case 495:
      final workers = _strings(a['workers']);
      final _Map tasks = a['tasks'];
      return packageWaves(tasks, workers);
    case 496:
      final out = <String, List>{};
      for (final key in ['windows', ..._strings(a['browsers'])]) {
        final [sha, fresh, passed] =
            (a['proofs'][key] ?? [null, false, []]) as List;
        out[key] = [
          for (final journey in a['journeys'])
            if (!_present(a['build']) ||
                sha != a['build'] ||
                fresh != true ||
                !passed.contains(journey))
              journey,
        ];
      }
      return out;
    case 497:
      final List queued = a['queued'];
      return {
        'lost': _diff(a['before'], a['restored']),
        'repeated': _intersection(a['confirmed'], queued),
        'unassigned': _diff(_diff(a['before'], a['confirmed']), queued),
        'duplicates': queued.length - queued.toSet().length,
      };
    case 498:
      return _measures(a['profile'], a['rows']);
    case 499:
      final author = a['author'], reviewer = a['reviewer'];
      final _Map proofs = a['proofs'];
      return {
        'independent':
            _present(author) &&
            _present(reviewer) &&
            _fold(author).isNotEmpty &&
            _fold(reviewer).isNotEmpty &&
            _fold(author) != _fold(reviewer) &&
            a['fresh'] == true,
        'missing': [
          for (final k in ['journeys', 'docs', 'rollback'])
            if (!_present(proofs[k])) k,
        ],
        if (proofs.containsKey('blockers'))
          'blockers': [
            for (final row in proofs['blockers'])
              if (row['closed'] != true)
                {
                  'issue': row['issue'],
                  'owner': row['owner'],
                  'retest': row['retest'],
                },
          ],
      };
    case 500:
      return _boardDecision(
        a['as_of'],
        a['max_age'],
        a['commit'],
        a['evidence'],
      );
    default:
      throw const FormatException();
  }
}

/// Assign each ready package to a distinct worker, in stable key order.
List<Map<String, String>> packageWaves(
  Map<String, dynamic> tasks,
  List<String> workers,
) {
  _check(
    workers.isNotEmpty &&
        workers.every((s) => s.trim().isNotEmpty) &&
        workers.toSet().length == workers.length,
  );
  final done = <String>{}, waves = <Map<String, String>>[];
  while (done.length < tasks.length) {
    final available = tasks.keys
        .where((k) => !done.contains(k) && done.containsAll(tasks[k]))
        .sorted();
    _check(available.isNotEmpty);
    final wave = {
      for (var i = 0; i < min(workers.length, available.length); i++)
        workers[i]: available[i],
    };
    waves.add(wave);
    done.addAll(wave.values);
  }
  return waves;
}
