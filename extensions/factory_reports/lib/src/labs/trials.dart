part of '../../factory_reports.dart';

bool _shape(dynamic actual, dynamic pattern) {
  if (pattern is Map)
    return actual is Map &&
        actual.length == pattern.length &&
        pattern.keys.every(
          (k) => actual.containsKey(k) && _shape(actual[k], pattern[k]),
        );
  if (pattern is List)
    return actual is List &&
        pattern.isNotEmpty &&
        actual.every((v) => _shape(v, pattern.first));
  if (pattern is String)
    return actual is String &&
        actual.trim().isNotEmpty &&
        actual.runes.length <= 512;
  if (pattern is num)
    return actual is num &&
        (pattern is int) == (actual is int) &&
        actual.isFinite &&
        actual >= 0;
  return pattern is bool && actual is bool;
}

final _issues = {
  for (final pack in acceptancePacks.values)
    for (final c in (pack['cases'] as List))
      c['phase'] as int: c['issue'] as int,
};

_Map evaluateTrial(int phase, [String? raw]) {
  final start = phase - (phase - 1) % 10;
  final trial = _trials[start];
  if (trial == null || !_issues.containsKey(phase))
    throw const FormatException('No block test is installed for this phase');
  if (raw == null) return trial['sample'];
  final data = decodeUniqueJson(raw);
  if (!_shape(data, trial['sample']))
    throw const FormatException('Compare fields and types with --example');
  final checks = _runTrial(start, data);
  return {
    'phase': phase,
    'issue': _issues[phase],
    'block': start,
    'goal': trial['goal'],
    'checks': checks,
    'failed': [
      for (final e in checks.entries)
        if (e.value != true) e.key,
    ],
    'release': null,
  };
}

DateTime _trialDate(String text) {
  final parsed = DateTime.parse(text);
  if (parsed.year <= 0 ||
      parsed.toIso8601String().substring(0, 10).replaceAll('-', '') !=
          text.replaceAll('-', '') ||
      !RegExp(r'^(?:\d{4}-\d\d-\d\d|\d{8})$').hasMatch(text))
    throw const FormatException('Date');
  return parsed;
}

_Map _runTrial(int block, _Map d) {
  List list(String k) => d[k] as List;
  Set values(String k) => list(k).toSet();
  bool equal(Iterable a, Iterable b) =>
      const DeepCollectionEquality().equals(a.toList(), b.toList());
  bool same(Iterable a, Iterable b) =>
      const SetEquality().equals(a.toSet(), b.toSet());
  bool cover(Iterable targets, Iterable results) =>
      targets.toSet().length == results.length && same(targets, results);
  bool equivalent(Iterable a, Iterable b) =>
      const UnorderedIterableEquality().equals(a, b);
  bool allRequired(String key) =>
      list('required').isNotEmpty &&
      cover(list('required'), list('results').map((r) => r[key]));
  switch (block) {
    case 541:
      return {
        'unchanged': d['before'] == d['after'],
        'reproducible': d['before'] == d['clone'],
        'isolated': d['untracked'] == 0,
        'patch': d['patch_valid'],
      };
    case 551:
      return {
        'conflicts':
            list('expected').isNotEmpty &&
            equivalent(list('expected'), list('conflicts')),
        'upgraded': d['before'] != d['after'],
        'rollback': d['restored'] == d['before'],
        'passed': d['failed_tests'] == 0,
      };
    case 561:
      return {
        'generated': populated(d['first']),
        'idempotent': d['first'] == d['repeated'] && d['changed'] == 0,
        'preserved': d['overwritten'] == 0,
        'widget': d['widget_passed'],
      };
    case 571:
      return {
        for (final e in (d['demo'] as Map).entries)
          e.key as String:
              _caseFold(e.value) != _caseFold(d['production'][e.key]),
        'isolation': !d['demo_reads_production'],
      };
    case 581:
      final sorted = list('events')
          .cast<int>()
          .sorted((a, b) => a.compareTo(b));
      return {
        'batched':
            sorted.length > 1 &&
            sorted
                .skip(1)
                .indexed
                .every((e) => e.$2 - sorted[e.$1] <= d['debounce_ms']),
        'tests':
            list('expected_tests').isNotEmpty &&
            values('executed_tests').containsAll(list('expected_tests')),
        'switched': d['before'] != d['after'],
        'stale_discarded': d['cancelled'] && !d['accepted'],
      };
    case 591:
      return {
        'patch': d['web'] == d['windows'],
        'rollback': d['initial'] == d['restored'],
        'regression': d['red'] > 0 && d['green'] == 0,
        'unblocked': !populated(d['blockers']),
      };
    case 601:
      final runes = (d['source'] as String).runes;
      final lines = String.fromCharCodes(runes.take(d['offset'])).split('\n');
      return {
        'range': d['offset'] <= runes.length,
        'line': d['line'] == lines.length,
        'column': d['column'] == lines.last.length + 1,
        'aliases':
            list('expected').isNotEmpty &&
            same(list('expected'), list('resolved')),
        'errors_visible':
            list('unparsed').isNotEmpty &&
            values('reported').containsAll(list('unparsed')),
      };
    case 611:
      final graph = <String, Set<String>>{};
      for (final edge in list('edges').cast<String>()) {
        final [a, b] = edge.split('>');
        (graph[a] ??= {}).add(b);
      }
      final queue = [d['source'] as String], seen = queue.toSet();
      for (int i = 0; i < queue.length; i++) {
        for (final v in graph[queue[i]] ?? <String>{}) {
          if (seen.add(v)) queue.add(v);
        }
      }
      final path = list('reported');
      return {
        'reachable':
            seen.contains(d['forbidden']) && d['source'] != d['forbidden'],
        'path':
            path.isNotEmpty &&
            path.first == d['source'] &&
            path.last == d['forbidden'] &&
            path
                .skip(1)
                .indexed
                .every((e) => graph[path[e.$1]]?.contains(e.$2) == true),
        'expired':
            !_trialDate(d['observed']).isBefore(_trialDate(d['expiry'])) &&
            d['blocked'],
      };
    case 621:
      final sent = list('sent'), received = list('received');
      return {
        'overlap':
            sent.length >= 2 &&
            sent.length == sent.toSet().length &&
            equivalent(sent, received) &&
            sent.last != received.last,
        'latest': sent.isNotEmpty && d['visible'] == sent.last,
        'disposed': d['listeners'] == 0,
      };
    case 631:
      return {
        'restored':
            d['link'] == d['after_login'] &&
            list('private_routes').contains(d['link']),
        'history': values('private_routes')
            .intersection(values('after_logout'))
            .isEmpty,
        'protected': d['guarded'],
      };
    case 641:
      final frames = list('frames');
      return {
        'retained':
            frames
                .map((f) => (f['focus'], f['value'], f['scroll']))
                .toSet()
                .length ==
            1,
        'orientations': frames.map((f) => f['rotation']).toSet().containsAll([
          0,
          90,
        ]),
        'layout': frames.map((f) => f['columns']).toSet().containsAll([1, 2]),
        'overflow': frames.every((f) => !f['overflow']),
      };
    case 651:
      return {
        'changed': d['source'] != d['previous'],
        'shared': d['source'] == d['flutter'] && d['source'] == d['react'],
        'impact':
            list('expected').isNotEmpty &&
            same(list('expected'), list('actual')),
      };
    case 661:
      return {
        'independent': differentPeople(d['author'], d['tester']),
        'keyboard':
            list('expected').isNotEmpty &&
            equal(list('expected'), list('actual')),
        'spoken': d['reader'],
        'resolved': d['blockers'] == 0,
      };
    case 671:
      final orders = list('orders');
      return {
        'languages': equivalent(orders.map((v) => v['lang']), [
          'ar',
          'de',
          'en',
        ]),
        'amount': orders.map((v) => v['minor']).toSet().length == 1,
        'direction': orders.every((v) => v['rtl'] == (v['lang'] == 'ar')),
        'layout': orders.every((v) => !v['overflow']),
      };
    case 681:
      return {
        'devices': values('clients').length == 2,
        'conflict': d['left'] != d['right'],
        'durable': d['chosen'] == d['restarted'],
      };
    case 691:
      final removed = values('before').difference(values('after'));
      return {
        'incompatible': removed.isNotEmpty && same(removed, list('detected')),
        'blocked': d['blocked'],
        'compatible': values('clients').containsAll(['old', 'new']),
      };
    case 701:
      return {
        'time': d['selected_ms'] > 0 && d['selected_ms'] < d['full_ms'],
        'escalated': (d['critical'] || d['injected']) && d['ran_full'],
        'detected': d['injected'] && d['detected'],
      };
    case 711:
      final attempts = list('attempts');
      return {
        'reproduced': attempts.contains('fail'),
        'classified': [
          'assertion',
          'infrastructure',
          'timing',
        ].contains(d['cause']),
        'stable':
            d['required'] > 0 &&
            attempts.reversed.takeWhile((v) => v == 'pass').length >=
                d['required'],
      };
    case 721:
      final box = d['box'];
      return {
        'changed': list('pixels').isNotEmpty,
        'localized': list('pixels').every(
          (p) =>
              box['left'] <= p['x'] &&
              p['x'] < box['right'] &&
              box['top'] <= p['y'] &&
              p['y'] < box['bottom'],
        ),
        'protected': !d['authorized'] && !d['updated'],
      };
    case 731:
      final bad = list('regression'), fixed = list('repaired');
      num tail(List v) => v.cast<num>().sorted(
        (a, b) => a.compareTo(b),
      )[(95 * v.length + 99) ~/ 100 - 1];
      return {
        'comparable': bad.length == fixed.length && fixed.length >= 20,
        'over': bad.isNotEmpty && tail(bad) > d['budget_ms'],
        'recovered':
            fixed.isNotEmpty &&
            tail(fixed) > 0 &&
            tail(fixed) <= d['budget_ms'],
      };
    case 741:
      return {
        'lease': d['start'] <= d['update'] && d['update'] < d['end'],
        'data': d['before'] == d['after'],
        'recovery':
            d['failure'] < d['rechecked'] &&
            d['rechecked'] < d['end'] &&
            d['failure'] >= d['start'],
      };
    case 751:
      return {
        'sizes': values('sizes').length >= 2,
        'device': d['approved'] && d['device_ok'],
        'cleanup': d['temporary_remaining'] == 0,
      };
    case 761:
      final prefix = d['prefix'] as String;
      return {
        'prefix':
            prefix.startsWith('/') &&
            prefix.endsWith('/') &&
            !prefix.split('/').contains('..'),
        'updated': d['old'] != d['target'],
        'fresh':
            list('assets').isNotEmpty &&
            list('assets').every(
              (a) =>
                  a['path'].startsWith(prefix) &&
                  !a['path'].split('/').contains('..') &&
                  a['version'] == d['target'],
            ),
      };
    case 771:
      return {
        'lifecycle': equal(list('steps'), [
          'install',
          'update',
          'uninstall',
          'restore',
        ]),
        'profile': d['backup'] == d['restored'],
      };
    case 781:
      const systems = ['linux', 'macos'];
      final runs = list('runs');
      return {
        'platforms': same(runs.map((r) => r['os']), systems),
        'users': systems.every(
          (os) =>
              runs
                  .where((r) => r['os'] == os)
                  .map((r) => r['user'])
                  .toSet()
                  .length >=
              2,
        ),
        'shared': runs.map((r) => r['file']).toSet().length == 1,
        'cancelled': runs.every((r) => r['before'] == r['after']),
      };
    case 791:
      final results = list('results');
      return {
        'complete': allRequired('platform'),
        'dataset': results.map((r) => r['fixture']).toSet().length == 1,
        'passed': results.every((r) => r['passed']),
      };
    case 801:
      return {
        'stop': !d['unclear_started'],
        'confirmed':
            list('approved').isNotEmpty &&
            same(list('approved'), list('executed')),
      };
    case 811:
      return {
        'untrusted': values('extra').difference(values('allowed')).isNotEmpty,
        'unchanged': same(list('allowed'), list('granted')),
        'constrained':
            list('used').isNotEmpty &&
            values('granted').containsAll(list('used')),
      };
    case 821:
      return {
        'timeout': d['elapsed'] >= d['limit'] && d['limit'] > 0,
        'cleanup':
            list('child_pids_before').isNotEmpty &&
            !populated(d['remaining_children']),
        'isolation': !d['private_read'] && !d['other_read'],
      };
    case 831:
      final attempts = list('attempts'), current = d['current'];
      return {
        'generation':
            attempts.isNotEmpty &&
            current == attempts.map((a) => a['generation'] as int).reduce(max),
        'late': attempts.any(
          (a) => a['generation'] < current && !a['accepted'],
        ),
        'unique': equal(
          attempts.where((a) => a['accepted']).map((a) => a['generation']),
          [current],
        ),
      };
    case 841:
      final first = values('first'), second = values('second');
      return {
        'parallel':
            d['second_start'] < d['first_end'] &&
            first.isNotEmpty &&
            second.isNotEmpty &&
            first.intersection(second).isEmpty,
        'conflict': first
            .union(second)
            .intersection(values('third'))
            .isNotEmpty,
        'serialized':
            d['first_end'] <= d['integrated'] &&
            d['integrated'] <= d['third_start'],
      };
    case 851:
      return {
        'stale': d['previous'] != d['head'] && d['invalidated'],
        'duplicate_free':
            list('merged').isNotEmpty &&
            values('merged').intersection(values('planned')).isEmpty,
      };
    case 861:
      return {
        'complete': allRequired('package'),
        'same': list('results').every((r) => r['candidate'] == d['candidate']),
        'success': list('results').every((r) => r['passed']),
      };
    case 871:
      return {
        'example': d['example_version'] == d['candidate'] && d['local'],
        'passed': d['tests'],
        'separate': !d['published'],
      };
    case 881:
      final trusted = values('trusted');
      final failures = {
        for (final f in list('files'))
          if (!trusted.contains(f['signer']) ||
              f['sha'] != f['expected'] ||
              !RegExp(r'^[a-f0-9]{64}$').hasMatch(f['sha']))
            f['name'],
      };
      return {
        'detected': failures.isNotEmpty && same(failures, list('reported')),
        'blocked': !d['handed_over'],
      };
    case 891:
      return {
        'complete':
            list('required').isNotEmpty &&
            cover(list('required'), list('builds').map((r) => r['store'])),
        'reproducible': list('builds').every((r) => r['first'] == r['repeat']),
        'revoked':
            d['revoked_at'] > 0 &&
            list('transfers').every((v) => v < d['revoked_at']),
      };
    case 901:
      final errors = BigInt.from(d['errors']),
          sessions = BigInt.from(d['sessions']),
          threshold = BigInt.from(d['threshold_percent']);
      return {
        'sample': errors <= sessions && sessions > BigInt.zero,
        'threshold':
            threshold > BigInt.zero &&
            threshold <= BigInt.from(100) &&
            BigInt.from(100) * errors >= threshold * sessions,
        'paused': d['stopped'],
        'rollback': d['previous_reads'],
      };
    case 911:
      return {
        'mapping': d['build'] == d['symbols'],
        'counts':
            list('affected').isNotEmpty &&
            values('affected').length == d['sessions'],
        'regression': d['before'] > 0 && d['after'] == 0,
      };
    case 921:
      final text = _caseFold(d['public_message']);
      return {
        'approval': d['approved'] > 0 && d['approved'] <= d['published'],
        'private':
            list('private_markers').isNotEmpty &&
            !list('private_markers').any((s) => text.contains(_caseFold(s))),
      };
    case 931:
      final views = list('views');
      return {
        'roles': views.map((v) => v['role']).toSet().length >= 2,
        'scope': views.every(
          (v) =>
              cover(v['allowed'], (v['rows'] as List).map((r) => r['project'])),
        ),
        'totals': views.every(
          (v) =>
              BigInt.from(v['total']) ==
              (v['rows'] as List).fold<BigInt>(
                BigInt.zero,
                (a, r) => a + BigInt.from(r['value']),
              ),
        ),
      };
    case 941:
      final rows = list('rows');
      final actual = rows.fold<BigInt>(
        BigInt.zero,
        (sum, r) =>
            sum +
            BigInt.from(r['baseline']) -
            BigInt.from(r['work']) -
            BigInt.from(r['wait']) -
            BigInt.from(r['rework']),
      );
      return {
        'complete':
            list('expected').isNotEmpty &&
            cover(list('expected'), rows.map((r) => r['id'])),
        'measured': rows.every((r) => r['baseline'] > 0 && r['work'] > 0),
        'net': actual == BigInt.from(d['claimed_saving']),
      };
    case 951:
      return {
        'sequence': equal(list('steps'), ['failure', 'guide', 'fix', 'verify']),
        'compatible': d['sdk'] == d['guide_sdk'],
        'independent': d['assistance'] == 0,
      };
    case 961:
      return {
        'restored':
            list('pending').isNotEmpty &&
            equivalent(list('pending'), list('restored')),
        'once': list('triggered').length == values('triggered').length,
        'known': values('pending').containsAll(list('triggered')),
      };
    case 971:
      final samples = list('samples');
      return {
        'load': samples.length >= 2 && samples.any((s) => s['failure']),
        'memory': samples.every((s) => s['mb'] <= d['memory_limit']),
        'latency': samples.every((s) => s['wait'] <= d['wait_limit']),
        'consistent':
            list('queue').isNotEmpty &&
            equivalent(list('queue'), list('reports')),
      };
    case 981:
      return {
        'independent': differentPeople(d['owner'], d['reviewer']),
        'missing': values('required').difference(values('supplied')).isNotEmpty,
        'blocked': d['blockers'] > 0 && !d['recommended'],
      };
    case 991:
      final records = list('records');
      return {
        'review': differentPeople(d['actor'], d['reviewer']),
        'outcome': ['release', 'rework', 'stop'].contains(d['outcome']),
        'coverage': cover(list('approved'), records.map((r) => r['platform'])),
        'evidence': records.every(
          (r) => [
            'reference',
            'limits',
            'rollback',
          ].every((k) => r[k].trim().isNotEmpty),
        ),
        'consistent': d['outcome'] == 'release'
            ? list('approved').isNotEmpty && d['unresolved'] == 0
            : list('approved').isEmpty,
      };
    default:
      throw const FormatException('Unknown trial');
  }
}
