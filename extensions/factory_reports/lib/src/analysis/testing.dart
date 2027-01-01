part of '../../factory_reports.dart';

List _testing(int phase, _Map data) {
  final tests = _rows(data, 'tests'), prs = _rows(data, 'prs');
  final measured = tests.where(
    (row) => ['passed', 'failed'].contains(row['result']),
  );
  final groups = groupBy(
    measured,
    (r) => (r['test'], r['commit'], r['platform'], r['sdk']),
  );
  switch (phase) {
    case 131:
      return groupBy(measured, (r) => r['test']).entries.map((e) {
        final failures = e.value.where((r) => r['result'] == 'failed').length;
        return {
          'test': e.key,
          'failures': failures,
          'total': e.value.length,
          'percent': _round(100 * failures / e.value.length),
        };
      }).toList();
    case 132:
    case 136:
      final result = [];
      for (final e in groups.entries) {
        final k = e.key;
        final group = [k.$1, k.$2, k.$3, k.$4];
        if (phase == 132 && e.value.length < 3)
          result.add({'group': group, 'count': e.value.length});
        if (phase == 136 &&
            e.value.length >= 3 &&
            e.value.every((r) => r['result'] == 'failed'))
          result.add({
            'group': group,
            'runs': e.value.map((x) => x['run']).toList()..sort(),
          });
      }
      return result;
    case 133:
    case 134:
      final key = phase == 133 ? 'sdk' : 'platform',
          other = phase == 133 ? 'platform' : 'sdk';
      final result = [];
      for (final e in groupBy(
        measured,
        (r) => (r['test'], r['commit'], r[key]),
      ).entries) {
        final variants = groupBy(e.value, (r) => r[other]);
        List matches(String result) => [
          for (final group in variants.entries)
            if (group.value.every((x) => x['result'] == result)) group.key,
        ]..sort();
        final passed = matches('passed'), failed = matches('failed');
        if (passed.isNotEmpty && failed.isNotEmpty)
          result.add({
            'group': [e.key.$1, e.key.$2, e.key.$3],
            'passed': passed,
            'failed': failed,
          });
      }
      return result;
    case 135:
      final cases = <(dynamic, dynamic, dynamic), Set<String>>{};
      for (final r in measured) {
        (cases[(r['commit'], r['platform'], r['sdk'])] ??= {}).add(r['test']);
      }
      final result = [];
      for (final pr in prs) {
        final a = pr['base']['commit'], b = pr['head']['commit'];
        final keys = {
          for (final k in cases.keys)
            if ([a, b].contains(k.$1)) (k.$2, k.$3),
        }.toList()..sort((x, y) => _cmp([x.$1, x.$2], [y.$1, y.$2]));
        for (final (platform, sdk) in keys) {
          final old = cases[(a, platform, sdk)],
              fresh = cases[(b, platform, sdk)];
          result.add({
            'pr': pr['number'],
            'platform': platform,
            'sdk': sdk,
            'added': old != null && fresh != null
                ? fresh.difference(old).sorted()
                : null,
            'removed': old != null && fresh != null
                ? old.difference(fresh).sorted()
                : null,
          });
        }
      }
      return result;
    case 137:
      final incomplete = tests.where(
        (r) => ['cancelled', 'incomplete'].contains(r['result']),
      );
      return [
        for (final e in groupBy(incomplete, (r) => r['run']).entries)
          {
            'run': e.key,
            'missing': [
              for (final r in e.value) [r['test'], r['result']],
            ],
          },
      ];
    case 138:
      final counts = _common([
        for (final e in groups.entries)
          if (e.value.map((r) => r['result']).toSet().length == 2)
            (e.key.$3, e.key.$4),
      ]);
      return [
        for (final e in counts)
          {'platform': e.key.$1, 'sdk': e.key.$2, 'unstable': e.value},
      ];
    case 139:
      final out = <_Map>[];
      for (final pr in prs) {
        final a = pr['base'], b = pr['head'];
        if (const DeepCollectionEquality().equals(
              a['environment'],
              b['environment'],
            ) &&
            a['coverage'] != null &&
            b['coverage'] != null &&
            b['coverage'] < a['coverage']) {
          out.add({
            'pr': pr['number'],
            'loss': _round(a['coverage'] - b['coverage']),
          });
        }
      }
      mergeSort(out, compare: (a, b) => b['loss'].compareTo(a['loss']));
      return out;
    default:
      final findings = <String, Set<String>>{};
      for (final pr in prs) {
        for (final f in pr['head']['findings'] ?? []) {
          (findings[f] ??= {}).add(pr['head']['commit']);
        }
      }
      return [
        for (final e in findings.entries)
          if (e.value.length > 1)
            {'finding': e.key, 'commits': e.value.sorted()},
      ];
  }
}
