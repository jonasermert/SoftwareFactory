part of '../../factory_reports.dart';

String _costKey(_Map row, String field) {
  final text = row[field];
  if (text is! String || text.trim().isEmpty)
    throw FormatException('missing $field');
  return text;
}

DateTime _costInstant(_Map row, String key) {
  final value = _costKey(row, key);
  final fields = RegExp(
    r'^(\d{4})-?(\d\d)-?(\d\d)[Tt ](\d\d)(?::?(\d\d)(?::?(\d\d)(?:[.,]\d+)?)?)?(?:[zZ]|[+-](\d\d)(?::?(\d\d))?)$',
  ).firstMatch(value);
  if (fields == null)
    throw const FormatException('Timestamp needs a UTC offset');
  int number(int i) => int.parse(fields[i] ?? '0');
  if (number(1) == 0 ||
      number(2) < 1 ||
      number(2) > 12 ||
      number(3) < 1 ||
      number(3) > DateTime.utc(number(1), number(2) + 1, 0).day ||
      number(4) > 23 ||
      number(5) > 59 ||
      number(6) > 59 ||
      number(7) > 23 ||
      number(8) > 59)
    throw const FormatException('Invalid timestamp');
  return DateTime.parse(value);
}

_Map compareAutomation(_Map data) {
  final minimum = _amount(data['minimum_pairs']),
      budget = _amount(data['budget_cents']),
      forecast = _amount(data['next_cents']);
  if (minimum == 0)
    throw const FormatException('minimum_pairs must be positive');
  final jobs = <String>{}, attempts = <String>{}, findings = <String>{};
  var costs = 0, paired = 0, saved = 0;
  var unknown = false;
  final pairs = <_Map>[], excluded = <_Map>[], counts = <String, int>{};
  for (final _Map job in data['jobs']) {
    final id = _costKey(job, 'id'), scope = _costKey(job, 'scope');
    if (!jobs.add(id)) throw const FormatException('duplicate job');
    final _Map baseline = job['baseline'] ?? <String, dynamic>{};
    final List runs = job['attempts'];
    var complete = runs.isNotEmpty && baseline['manual_s'] != null;
    var matches = baseline['scope'] == scope;
    var manual = 0, rework = 0, spend = 0;
    var wait = 0.0;
    for (final _Map run in runs) {
      if (!attempts.add(_costKey(run, 'id')))
        throw const FormatException('duplicate attempt');
      matches &= _costKey(run, 'scope') == scope;
      if (run['cost_cents'] == null) {
        unknown = true;
        complete = false;
      } else {
        spend = _total(spend, _amount(run['cost_cents']));
      }
      if ([
        'manual_s',
        'rework_s',
        'queued',
        'started',
      ].any((k) => run[k] == null))
        complete = false;
      manual = _total(manual, _amount(run['manual_s'] ?? 0));
      rework = _total(rework, _amount(run['rework_s'] ?? 0));
      if (run['queued'] != null && run['started'] != null) {
        final delay = _costInstant(
          run,
          'started',
        ).difference(_costInstant(run, 'queued'));
        if (delay.isNegative)
          throw const FormatException('start precedes queue');
        wait += delay.inMicroseconds / Duration.microsecondsPerSecond;
      }
      for (final _Map finding in run['findings'] ?? const []) {
        if (!findings.add(_costKey(finding, 'id')))
          throw const FormatException('duplicate finding');
        final severity = _costKey(finding, 'severity'),
            review = _costKey(finding, 'review');
        if (!['low', 'medium', 'high', 'critical'].contains(severity) ||
            !['confirmed', 'pending', 'false_positive'].contains(review))
          throw const FormatException('invalid finding');
        final category = review == 'confirmed' ? severity : review;
        counts[category] = (counts[category] ?? 0) + 1;
      }
    }
    costs = _total(costs, spend);
    if (!matches || !complete || job['completed'] != true) {
      excluded.add({
        'id': id,
        'reason': !matches
            ? 'scope'
            : !complete
            ? 'missing'
            : 'unfinished',
      });
      continue;
    }
    final base = _amount(baseline['manual_s']);
    final gain = base - _total(manual, rework);
    final next = saved + gain;
    if (gain > 0 && next < saved || gain < 0 && next > saved)
      throw const FormatException('duration overflow');
    saved = next;
    paired = _total(paired, spend);
    pairs.add({
      'id': id,
      'scope': scope,
      'baseline_s': base,
      'manual_s': manual,
      'rework_s': rework,
      'saved_s': gain,
      'queue_s': wait,
      'retries': runs.length - 1,
      'cost_cents': spend,
    });
  }
  if (jobs.isEmpty) throw const FormatException('empty job list');
  return {
    'pairs': pairs,
    'excluded': excluded,
    'small_sample': pairs.length < minimum,
    'saved_s': pairs.isEmpty ? null : saved,
    'paired_cents': pairs.isEmpty ? null : paired,
    'known_cents': costs,
    'incomplete_costs': unknown,
    'budget_warning': unknown || forecast > budget - costs,
    'findings': counts,
  };
}

/// Decimal accumulation retains significant trailing zeros in report text.
/// Round each addition to 28 significant digits, ties to even.
class _PatchSubtotal {
  var units = BigInt.zero;
  int exponent = 0;
  static final _number = RegExp(
    r'^([+-]?)(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$',
  );
  static final _ten = BigInt.from(10);
  void add(Object value) {
    final m = _number.firstMatch(value.toString().trim());
    if (m == null) throw const FormatException('invalid cost');
    final fraction = m[3] ?? '';
    final digits = m[2]! + fraction;
    if (digits.isEmpty || digits.length > 4096)
      throw const FormatException('invalid cost');
    final amount = BigInt.parse(digits, radix: 10);
    final shift = int.parse(m[4] ?? '0');
    if (shift < -1000026 ||
        shift > 999999 ||
        m[1] == '-' && amount != BigInt.zero)
      throw const FormatException('invalid cost');
    final power = shift - fraction.length;
    final common = min(exponent, power);
    // Keep the larger operand exact. Only the smaller operand can fall
    // below the guard positions, so no two discarded tails can carry.
    final width = amount.toString().length;
    final biggest = max<int>(
      units == BigInt.zero ? -1000026 : exponent + units.toString().length - 1,
      amount == BigInt.zero ? -1000026 : power + width - 1,
    );
    final working = max<int>(common, biggest - max<int>(30, width + 1));
    BigInt align(BigInt n, int e) {
      if (n == BigInt.zero) return n;
      if (e >= working) return n * _ten.pow(e - working);
      final delta = working - e;
      if (delta >= n.toString().length) return BigInt.one;
      final div = _ten.pow(delta);
      final high = n ~/ div;
      return n % div == BigInt.zero || high.isOdd ? high : high + BigInt.one;
    }

    units = align(units, exponent) + align(amount, power);
    exponent = working;
    final drop = max(units.toString().length - 28, -1000026 - exponent);
    if (drop > 0) {
      final factor = _ten.pow(drop);
      final rest = units % factor;
      units = units ~/ factor;
      if (rest * BigInt.two > factor ||
          rest * BigInt.two == factor && units.isOdd)
        units += BigInt.one;
      exponent += drop;
      if (units.toString().length > 28) {
        units = units ~/ _ten;
        exponent++;
      }
    }
    if (exponent + units.toString().length - 1 > 999999)
      throw const FormatException('cost overflow');
  }

  @override
  String toString() {
    final digits = units.toString();
    final index = digits.length + exponent;
    if (exponent > 0 || index < -5) {
      final mantissa = digits.length == 1
          ? digits
          : '${digits[0]}.${digits.substring(1)}';
      return '${mantissa}E${index >= 1 ? "+" : ""}${index - 1}';
    }
    if (exponent == 0) return digits;
    if (index <= 0) return '0.${"0" * (-index)}$digits';
    return '${digits.substring(0, index)}.${digits.substring(index)}';
  }
}

_Map patchCost(_Map plan, _Map observations, String digest) {
  if (plan['patchSha256'] != digest ||
      observations['patch'] != digest ||
      !plan.containsKey('issue') ||
      !plan.containsKey('base') ||
      observations['issue'] != plan['issue'] ||
      observations['base'] != plan['base'] ||
      !plan.containsKey('durationMs'))
    throw const FormatException('stale patch evidence');
  if (!RegExp(r'^[A-Z]{3}$').hasMatch(observations['currency']))
    throw const FormatException('currency');
  final total = _PatchSubtotal();
  final missing = <String>[];
  final _Map costs = observations['costs'], targets = observations['targets'];
  for (final e in costs.entries) {
    if (e.value == null) {
      missing.add(e.key);
    } else {
      total.add(e.value);
    }
  }
  final gaps = [
    ...observations['blockers'] as List,
    if (costs.isEmpty || missing.isNotEmpty) 'incomplete costs',
    if (plan['rollback'] != true) 'rollback',
    if (targets.entries
            .where((e) => e.key.trim().isNotEmpty && e.value == true)
            .length <
        2)
      'two platforms',
    if (!differentPeople(observations['author'], observations['reviewer']) ||
        !populated(observations['feedback']))
      'independent feedback',
  ];
  return {
    'issue': plan['issue'],
    'patch': digest,
    'durationMs': plan['durationMs'],
    'knownSubtotal': total.toString(),
    'currency': observations['currency'],
    'missingCosts': missing.sorted(),
    'blockers': gaps,
    'release': null,
  };
}
