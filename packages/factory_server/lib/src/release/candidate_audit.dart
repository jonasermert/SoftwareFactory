part of '../../factory_server.dart';

bool _candidateLabel(dynamic v) =>
    v is String &&
    v.trim().isNotEmpty &&
    v.trim().runes.length <= 200 &&
    !RegExp(r'[\p{C}\p{Z}]', unicode: true).hasMatch(v.replaceAll(' ', ''));

RowData? _costDifference(RowData? before, RowData? after) {
  if (before == null ||
      after == null ||
      !_candidateLabel(before['sample']) ||
      before['sample'] != after['sample'])
    return null;
  final delta = <String, int>{};
  for (final key in ['workMinutes', 'waitMinutes', 'reworkMinutes']) {
    final a = before[key], b = after[key];
    if (a is! int || b is! int || a < 0 || b < 0) return null;
    delta[key] = b - a;
  }
  final total = delta.values.fold(
    BigInt.zero,
    (sum, n) => sum + BigInt.from(n),
  );
  _evidence(total.isValidInt);
  return {...delta, 'totalMinutes': total.toInt()};
}

RowData auditCandidate(RowData data, String head, DateTime clock) {
  _sha(head);
  _evidence(data['schema'] == 'factory.candidate.v1' && data['commit'] == head);
  final targets = data['platforms'] as RowData,
      required = (data['required'] as List).cast<String>();
  final decision = data['decision'];
  _evidence(
    required.isNotEmpty &&
        required.every(_candidateLabel) &&
        required.toSet().length == required.length &&
        targets.keys.every(required.contains) &&
        ['release', 'stop', 'rework'].contains(decision),
  );
  final cost = _costDifference(data['phase500'], data['current']);
  final blockers = [
    if (!_candidateLabel(data['owner']) ||
        !_candidateLabel(data['reviewer']) ||
        !reports.differentPeople(data['owner'], data['reviewer']))
      'independent-review',
    for (final key in [
      'installationGuide',
      'operationsGuide',
      'reviewReference',
      'rationale',
    ])
      if (!_candidateLabel(data[key])) key,
    if (cost == null) 'cost-comparison',
  ];
  final rows = <RowData>[];
  for (final name in required) {
    final item = targets[name];
    if (!reports.populated(item)) {
      rows.add({
        'platform': name,
        'blockers': ['platform-missing'],
      });
      continue;
    }
    _evidence(item is RowData);
    final errors = [
      if (item['commit'] != head) 'commit',
      if (item['mode'] != 'real' || item['passed'] != true) 'test',
      if (!_candidateLabel(item['reference'])) 'reference',
      if (!_candidateLabel(item['limits'])) 'limits',
      if (!_candidateLabel(item['rollback']) || item['rollbackTested'] != true)
        'rollback',
    ];
    try {
      DateTime instant(String text) {
        _reportDate(text);
        return DateTime.parse(text);
      }

      if (instant(item['checkedAt']).isAfter(clock) ||
          !clock.isBefore(instant(item['validUntil'])))
        errors.add('expired-or-future');
    } catch (_) {
      errors.add('time');
    }
    final risks = item['risks'];
    if (risks is! List) {
      errors.add('risk-inventory');
    } else {
      for (final (index, risk) in risks.indexed) {
        _evidence(risk is RowData);
        if (!_candidateLabel(risk['owner']) ||
            !_candidateLabel(risk['reference']))
          errors.add('risk-${index + 1}-owner-or-reference');
        if (risk['state'] != 'resolved')
          errors.add('risk-${index + 1}-unresolved');
      }
    }
    rows.add({'platform': name, 'blockers': errors});
  }
  final complete = blockers.isEmpty && rows.every((r) => r['blockers'].isEmpty);
  final utc = clock.toUtc(), iso = clock.toUtc().toIso8601String();
  final stamp = utc.microsecond != 0
      ? iso
      : utc.millisecond != 0
      ? iso.replaceFirst('Z', '000Z')
      : iso.replaceFirst('.000Z', 'Z');
  return {
    'schema': 'factory.release-review.v1',
    'commit': head,
    'decision': decision,
    'checkedAt': stamp.replaceFirst('Z', '+00:00'),
    'globalBlockers': blockers,
    'platforms': rows,
    'differenceFrom500': cost,
    'evidenceComplete': complete,
    'inconsistent': decision == 'release' && !complete,
    'release': null,
  };
}
