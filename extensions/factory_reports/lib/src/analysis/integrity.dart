part of '../../factory_reports.dart';

/// Evaluate each supplied rule independently and checksum the complete summary
/// including omissions. Missing inputs must not produce an all-clear result.
List bundleIntegrity(_Map data, {Set<int>? rules}) {
  final missing = <int>[];
  final results = <String, List>{};
  for (var n = 191; n < 200; n++) {
    if (rules != null && !rules.contains(n)) {
      missing.add(n);
      continue;
    }
    try {
      results['$n'] = _integrity(n, data);
    } catch (_) {
      missing.add(n);
    }
  }
  final report = {
    'project': data['project'] ?? '',
    'missing': missing,
    'findings': results,
  };
  return [
    {...report, "sha256": orderHash(report)},
  ];
}

List _integrity(int phase, _Map data) {
  final output = [];
  final runs = _rows(data, 'runs');
  switch (phase) {
    case 191:
      for (final order in _rows(data, 'orders')) {
        try {
          verifyOrder(order);
        } on FormatException {
          output.add({
            'task': order['taskId'],
            'version': order['version'],
            'invalid': true,
          });
        }
      }
      return output;
    case 192:
      final orders = {
        for (final o in _rows(data, 'orders')) (o['taskId'], o['version']): o,
      };
      for (final vote in _rows(data, 'votes')) {
        final ref = orders[(vote['task'], vote['version'])];
        if (ref == null ||
            vote['sha'] != ref['sha256'] ||
            vote['head'] != ref['commit']) {
          output.add({
            for (final k in ['task', 'version', 'stage']) k: vote[k],
          });
        }
      }
      return output;
    case 193:
      final refs = {
        for (final o in _rows(data, 'orders'))
          (o['taskId'], o['version'], o['commit'], o['sha256']),
      };
      return [
        for (final j in runs)
          if (!refs.contains((j['task'], j['version'], j['head'], j['sha'])))
            {'run': j['id'], 'task': j['task'], 'version': j['version']},
      ];
    case 194:
      for (final j in runs.where((j) => j['state'] == 'passed')) {
        final checks = j['checks'] as List;
        final missing = [
          for (final k in checks)
            if (j['results'][k]?['ok'] != true) k,
        ];
        if (missing.isNotEmpty || checks.isEmpty)
          output.add({
            'run': j['id'],
            'missing': missing.isEmpty ? ['Test plan missing'] : missing,
          });
      }
      return output;
    case 195:
      final index = {for (final j in runs) j['id']: j};
      for (final j in runs) {
        if (!populated(j['parent'])) continue;
        final parent = index[j['parent']];
        if (parent == null ||
            j['id'] == parent['id'] ||
            ['task', 'version', 'sha', 'head'].any((k) => j[k] != parent[k])) {
          output.add({'run': j['id'], 'parent': j['parent']});
        }
      }
      return output;
    case 196:
      final parents = {for (final j in runs) j['id']: j['parent']};
      final done = <dynamic>{};
      for (final start in parents.keys) {
        final chain = <dynamic, int>{};
        var current = start;
        while (parents.containsKey(current) && !done.contains(current)) {
          final index = chain[current];
          if (index != null) {
            output.add(chain.keys.skip(index).toList()..sort());
            break;
          }
          chain[current] = chain.length;
          current = parents[current];
        }
        done.addAll(chain.keys);
      }
      return output;
    case 197:
      for (final j in runs) {
        final profile = j['profile'];
        if (!populated(profile) ||
            profile['sha256'] !=
                orderHash({...profile as Map}..remove('sha256'))) {
          output.add({
            'run': j['id'],
            'issue': !populated(profile)
                ? 'Profile missing'
                : 'Digest different',
          });
        }
      }
      return output;
    case 198:
      final receipt = RegExp(r'^[a-f0-9]{64}$');
      return [
        for (final j in runs)
          if (populated(j['node']) &&
              ['passed', 'failed'].contains(j['state']) &&
              !receipt.hasMatch(data['receipts']?[j['id']] ?? ''))
            {'run': j['id'], 'node': j['node']},
      ];
    case 199:
      return [
        for (final j in runs)
          for (final e in (j['results'] as Map).entries)
            if (e.value['start'] == null ||
                e.value['end'] == null ||
                e.value['end'] < e.value['start'])
              {'run': j['id'], 'step': e.key},
      ];
    case 200:
      return bundleIntegrity(data);
  }
  throw const FormatException('Unknown integrity rule');
}
