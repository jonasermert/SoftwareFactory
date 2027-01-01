part of '../../factory_reports.dart';

List _ci(int phase, _Map data) {
  final ci = _rows(data, 'ci');
  List<_Map> jobs(_Map row) => _rows(row, 'jobs');
  _Map identity(_Map row) => {'run': row['id'], 'attempt': row['attempt']};
  switch (phase) {
    case 121:
      return [
        for (final r in ci)
          {
            'workflow': r['workflow'],
            ...identity(r),
            'before': jobs(r).where((j) => j['state'] == 'before-steps').length,
          },
      ];
    case 122:
      return [
        for (final r in ci)
          for (final j in jobs(r))
            if (j['state'] == 'step-failed')
              {
                ...identity(r),
                'job': j['job'],
                'first': j['first'],
                'cause': j['message'],
              },
      ];
    case 123:
    case 124:
      final groups = <(dynamic, dynamic, dynamic), List<List>>{};
      for (final r in ci) {
        for (final job in jobs(r)) {
          (groups[(r['commit'], r['id'], job['job'])] ??= []).add([
            r['attempt'],
            job['state'],
          ]);
        }
      }
      final result = [];
      for (final e in groups.entries) {
        final (commit, id, job) = e.key;
        final attempts = e.value..sort(_cmp);
        final first = attempts.first[1], last = attempts.last[1];
        if (phase == 123 && attempts.any((x) => x[1] != first)) {
          result.add({
            'commit': commit,
            'run': id,
            'job': job,
            'attempts': attempts,
          });
        }
        if (phase == 124 &&
            attempts.length > 1 &&
            ['step-failed', 'before-steps', 'interrupted'].contains(first)) {
          result.add({
            'run': id,
            'job': job,
            'first': first,
            'last': last,
            'recovered': last == 'passed',
          });
        }
      }
      return result;
    case 125:
    case 126:
      final required = phase == 125
          ? ['browser (chromium)', 'browser (firefox)', 'browser (webkit)']
          : ['container (amd64)', 'container (arm64)'];
      final groups = <String, Map<String, (List, String)>>{};
      for (final r in ci.where((r) => r['workflow'] == 'Web acceptance')) {
        final states = groups[r['commit']] ??= {};
        final order = [r['id'], r['attempt']];
        for (final job in jobs(r)) {
          final name = job['job'];
          if (!states.containsKey(name) || _cmp(states[name]!.$1, order) < 0)
            states[name] = (order, job['state'] as String);
        }
      }
      return [
        for (final e in groups.entries)
          {
            'commit': e.key,
            'open': [
              for (final k in required)
                if (e.value[k]?.$2 != 'passed') k,
            ],
          },
      ];
    case 127:
      return [
        for (final r in ci)
          if (jobs(r)
              .any((j) => j['job'] == 'publish' && j['state'] == 'skipped'))
            {
              ...identity(r),
              'builds': [
                for (final j in jobs(r))
                  if (j['job'] != 'publish') [j['job'], j['state']],
              ],
            },
      ];
    case 128:
      return [
        for (final r in ci)
          if (jobs(r).isEmpty || populated(r['partial']))
            {
              ...identity(r),
              'jobs': jobs(r).length,
              'partial': populated(r['partial']),
            },
      ];
    case 129:
      final covered = {
        for (final r in ci)
          if (jobs(r).isNotEmpty &&
              !populated(r['partial']) &&
              jobs(r).every((j) => j['state'] == 'passed'))
            r['commit'],
      };
      return [
        for (final r in _rows(data, 'runs'))
          if (!populated(r['node']) &&
              r['state'] == 'passed' &&
              !covered.contains(r['head']))
            {'local': r['id'], 'commit': r['head']},
      ];
    default:
      final groups = <String, Map<String, Set<String>>>{};
      for (final r in ci) {
        final workflow = r['workflow'];
        if (!['Windows Desktop', 'Web acceptance'].contains(workflow)) continue;
        final states = (groups[r['commit']] ??= {})[workflow] ??= {};
        states.addAll([
          for (final j in jobs(r))
            if (j['job'] != 'publish') j['state'],
        ]);
        if (populated(r['partial'])) states.add('partial');
      }
      return groups.entries.map((e) {
        final web = e.value['Web acceptance'] ?? <String>{},
            win = e.value['Windows Desktop'] ?? <String>{};
        return {
          'commit': e.key,
          'web': web.sorted(),
          'windows': win.sorted(),
          'open': [web, win].any((s) => s.length != 1 || s.single != 'passed'),
        };
      }).toList();
  }
}
