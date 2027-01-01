part of '../../factory_server.dart';

bool _pilotProof(int phase, RowData evidence) {
  if (phase < 97) return true;
  final proof = evidence['pilot'];
  if (proof is! RowData) return false;
  bool named(String key) => _filled(proof[key]);
  if (!named('operator') || !named('reviewer')) return false;
  String identity(String key) => proof[key]
      .trim()
      .toLowerCase()
      .replaceAll('ß', 'ss')
      .replaceAll('ς', 'σ');
  if (identity('operator') == identity('reviewer')) return false;
  if (phase == 97) {
    final screens = proof['screens'];
    return ['android', 'regression', 'correction'].every(named) &&
        screens is List &&
        screens
                .whereType<String>()
                .where(_filled)
                .map((v) => v.trim())
                .toSet()
                .length >=
            2;
  }
  if (phase == 98) {
    final consumers = proof['consumers'];
    return named('rollback') &&
        consumers is RowData &&
        consumers.length >= 2 &&
        consumers.entries.every(
          (e) =>
              _filled(e.key) &&
              e.value is String &&
              RegExp(r'^[0-9a-f]{40}$').hasMatch(e.value),
        );
  }
  return ['installation', 'recovery', 'blockedOrder'].every(named);
}

/// This reports operator-supplied evidence. It does not publish releases or
/// change the referenced GitHub issues.
RowData phaseReview(String head, RowData data, int stamp) {
  _sha(head);
  final rows = <RowData>[], open = <int>[];
  final phases = data['phases'] as RowData? ?? {};
  for (var phase = 61; phase < 100; phase++) {
    final evidence = phases['$phase'] as RowData? ?? <String, dynamic>{};
    var status = 'missing';
    final at = evidence['at'];
    if (_filled(evidence['reference'])) {
      status = 'stale';
      if (evidence['commit'] == head &&
          at is int &&
          at <= stamp &&
          stamp - at <= 30 * 86400) {
        status = evidence['passed'] == true && _pilotProof(phase, evidence)
            ? 'verified'
            : 'open';
      }
    }
    final issue = phase + 43;
    if (status != 'verified') open.add(issue);
    rows.add({
      'phase': phase,
      'issue': issue,
      'status': status,
      'evidence': evidence,
    });
  }
  final before = data['base'] as RowData? ?? {},
      current = data['current'] as RowData? ?? {};
  final same =
      before['commit'] == stableCandidate &&
      current['commit'] == head &&
      reports.populated(before['profile']) &&
      const DeepCollectionEquality().equals(
        before['profile'],
        current['profile'],
      );
  final changes = <String, dynamic>{};
  for (final key in ['durationSeconds', 'successRate', 'manualSteps', 'cost']) {
    final a = before[key], b = current[key];
    final units =
        key != 'cost' ||
        reports.populated(before['currency']) &&
            before['currency'] == current['currency'];
    if (same &&
        units &&
        a is num &&
        b is num &&
        a.isFinite &&
        b.isFinite &&
        a >= 0 &&
        b >= 0 &&
        (key != 'successRate' || max(a, b) <= 1)) {
      changes[key] = b - a;
    } else {
      changes[key] = 'Not comparable';
    }
  }
  return {
    'commit': head,
    'baseline': stableCandidate,
    'rows': rows,
    'changes': changes,
    'openIssues': open,
  };
}

extension _PhaseAcceptance on _OperationsPage {
  Future<List<RowData>> phaseAcceptance() async {
    if (project != 'softwarefactory')
      return [_card('Open the full acceptance review in softwarefactory', [])];
    final head = app.links().containsKey(project)
        ? await app.checkoutHead(project)
        : null;
    if (head == null) return [_card('Confirmed checkout missing', [])];
    if (op.isNotEmpty) requireRole(adminOnly: true);
    final raw = op == 'load'
        ? objectField()
        : await get('acceptance', 'inputs') ?? <String, dynamic>{};
    final result = phaseReview(head, raw, now);
    if (op == 'load') await save('acceptance', 'inputs', raw);
    final token = _orderHash([raw, result]);
    final choices = ['Delays', if (result['openIssues'].isEmpty) 'Approve'];
    const notes = {
      'Reason': 'Reason',
      'Risks': 'Open risks',
      'Rollback': 'Backslide plan',
      'Priorities': 'Next steps in order',
    };
    if (op == 'decision') {
      _allowed(
        ref == token &&
            choices.contains(fields['Decision']) &&
            notes.keys.every((k) => _filled(fields[k])) &&
            await app.checkoutHead(project) == head,
      );
      await keepVersion('releaseReview', {
        'result': result,
        'source': raw,
        'actor': actor['name'],
        'time': now,
        'decision': fields,
      });
    }
    return [
      _report(
        'Acceptance · Manually reported supporting documents',
        result,
        [
          head,
          _literal(result['changes']),
          for (final r in result['rows'])
            "Phase ${r['phase']} · #${r['issue']} · ${r['status']}",
        ],
        actions: [
          if (admin) ...[
            _choice('Accepting evidence', 'load', '', {
              'Enter JSON': 'phases, base, current laut docs/delivery/acceptance-100.md',
            }),
            _choice('Recording of decision', 'decision', token, {
              'Decision': choices,
              ...notes,
            }),
          ],
        ],
      ),
      for (final row in (await all('releaseReview')).take(5))
        _report(row['result']['commit'], row, [
          row['actor'],
          _literal(row['decision']),
        ]),
    ];
  }
}
