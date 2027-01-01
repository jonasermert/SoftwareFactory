part of '../../factory_server.dart';

String _candidateId() {
  final bytes = _random(16);
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

const _candidateStages = [
  (44, 100),
  (208, 500),
  (501, 540),
  (541, 570),
  (571, 600),
  (601, 700),
  (701, 800),
  (801, 900),
  (901, 990),
];

extension _CandidateDecision on _OperationsPage {
  Future<RowData> _candidateEvidence(
    _ReportTree tree,
    RowData data,
    int clock,
    Map<String, String> accounts,
  ) async {
    final head = tree.head, records = await _latestProofs();
    final overview = reports.phaseOverview(project, head, clock, records);
    final index = {
      for (final row in (overview['entries'] as List).cast<RowData>())
        if (row['phase'] <= 990) row['phase'] as int: row,
    };
    for (final (i, issue) in [
      413,
      412,
      for (int n = 414; n < 425; n++) n,
    ].indexed) {
      final phase = 208 + i;
      index[phase] = {
        'phase': phase,
        'issue': issue,
        'section': 'Terminal and templates',
        'status': reports.labStatus(records[phase], head, clock),
      };
    }
    final selected = data.containsKey('criteria')
        ? (data['criteria'] as List).cast<int>()
        : index.keys.toList();
    _allowed(
      selected.every(index.containsKey) &&
          selected.toSet().length == selected.length,
    );
    final gaps = [
      if (selected.length < index.length &&
          !_candidateLabel(data['scopeReason']))
        'scope',
      for (final (first, last) in _candidateStages)
        if (!selected.any((n) => n >= first && n <= last)) 'stage-$first',
    ];
    final checks = <RowData>[];
    for (final n in selected.sorted((a, b) => a.compareTo(b))) {
      final row = records[n] ?? {};
      String status = index[n]!['status'];
      if (status == 'verified') {
        final time = row['submitted'] ?? row['time'];
        final review = row['review'];
        if (time is! int || clock < time || clock - time > reports.phaseAge) {
          status = 'expired';
        } else if (row.containsKey('submitted') &&
            (review['at'] is! int ||
                review['at'] < time ||
                review['at'] > clock ||
                review['accepted'] != true ||
                !reports.differentPeople(review['reviewer'], row['author']))) {
          status = 'Review review';
        }
      }
      checks.add({...index[n]!, 'status': status, 'proof': _orderHash(row)});
      if (status != 'verified') gaps.add('phase-$n');
    }
    final trial = await get('rehearsal', 'latest') ?? {};
    final review = trial['review'] ?? {};
    if (!(trial['commit'] == head &&
        _filled(trial['sha256']) &&
        review['accepted'] == true &&
        reports.differentPeople(trial['author'], review['actor']) &&
        trial['time'] is int &&
        review['time'] is int &&
        trial['time'] >= clock - reports.phaseAge &&
        trial['time'] <= review['time'] &&
        review['time'] <= clock))
      gaps.add('rehearsal');
    final guides = <String, String>{};
    for (final k in ['installationGuide', 'operationsGuide']) {
      final path = data[k], file = tree.files[path];
      if (path is! String ||
          !path.endsWith('.md') ||
          file == null ||
          !['100644', '100755'].contains(file['mode']) ||
          file['size'] == 0) {
        gaps.add('$k-file');
      } else {
        guides[path] = file['oid'];
      }
    }
    if (guides.length != 2) gaps.add('two-guides');
    for (final e in (data['platforms'] as RowData).entries) {
      final risks = e.value?['risks'];
      if (risks is! List) continue;
      for (final (i, risk) in risks.indexed) {
        if (!['operator', 'admin'].contains(accounts[risk['owner']]))
          gaps.add('${e.key}-risk-${i + 1}-account');
      }
    }
    return {
      'checks': checks,
      'excluded': index.keys
          .toSet()
          .difference(selected.toSet())
          .sorted((a, b) => a.compareTo(b)),
      'guides': guides,
      'trial': _orderHash(trial),
      'bundle': trial['sha256'],
      'gaps': gaps,
    };
  }

  Future<RowData> _assessment(_ReportTree tree, RowData row, int clock) async {
    final data = row['candidate'] as RowData,
        review = row['review'] ?? {},
        people = await members();
    final audit = auditCandidate(
      {
        ...data,
        'owner': row['author'],
        'reviewer': review['actor'],
        'reviewReference': review['note'],
      },
      tree.head,
      DateTime.fromMillisecondsSinceEpoch(clock * 1000, isUtc: true),
    );
    final proof = await _candidateEvidence(tree, data, clock, people);
    final blockers = <String>[...audit['globalBlockers'], ...proof['gaps']];
    if (review['accepted'] != true) {
      blockers.add('review-pending-or-rejected');
    } else if (review['proof'] != _orderHash(proof) ||
        review['time'] < row['time'] ||
        clock < review['time'] ||
        !['admin', 'operator'].contains(people[review['actor']])) {
      blockers.add('review-stale');
    }
    if (data['decision'] != 'release') blockers.add('no-release-proposal');
    return {
      'proof': proof,
      'blockers': blockers,
      'platforms': audit['platforms'],
      'delta': audit['differenceFrom500'],
      'ready': blockers.isEmpty && audit['evidenceComplete'] == true,
    };
  }

  Future<List<RowData>> decisionPanel() async {
    final tree = await linkedTree(),
        head = tree?.head,
        name = actor['name'],
        clock = now;
    RowData row = await get('decision', 'latest') ?? {};
    var current =
        head != null && row.isNotEmpty && row['candidate']['commit'] == head;
    RowData state = current ? await _assessment(tree!, row, clock) : {};
    String token() => _orderHash([head, row, state]);
    if (op.isNotEmpty) {
      requireRole();
      _allowed(head != null && ref == token(), 'Data modified. Update view.');
      if (op == 'propose') {
        final raw = fields['JSON'] as String;
        _allowed(raw.runes.length <= 48000);
        final data = decodeUniqueJson(raw) as RowData;
        _allowed(data['commit'] == head);
        for (final key in ['owner', 'reviewer', 'reviewReference']) {
          data.remove(key);
        }
        row = {
          'id': _candidateId(),
          'candidate': data,
          'author': name,
          'time': clock,
        };
      } else {
        _allowed(current && row['final'] == null);
        final reason = _field('Reason', 200);
        if (['endorse', 'reject'].contains(op)) {
          _allowed(
            row['review'] == null &&
                reports.differentPeople(name, row['author']),
          );
          row['review'] = {
            'actor': name,
            'time': clock,
            'note': reason,
            'accepted': op == 'endorse',
            'proof': _orderHash(state['proof']),
          };
        } else {
          requireRole(adminOnly: true);
          _allowed(['release', 'stop', 'rework'].contains(op));
          if (op == 'release') {
            _allowed(
              state['ready'] == true &&
                  reports.differentPeople(name, row['review']['actor']),
              'Release blocked.',
            );
          }
          row['final'] = {
            'actor': name,
            'time': clock,
            'decision': op,
            'reason': reason,
            'approved': op == 'release' ? row['candidate']['required'] : [],
            'assessment': state,
          };
          await save('decision_archive', row['id'], row);
        }
      }
      state = await _assessment(tree!, row, clock);
      _allowed(await _proofHead() == head);
      current = true;
      await keepVersion('decision_history', row);
      await save('decision', 'latest', row);
    }
    final key = token();
    const reason = {'Reason': 'Supporting documents and justification'};
    final actions = <RowData>[
      if (head != null && operator) ...[
        _choice('Proposal for a proposal', 'propose', key, {
          'JSON': 'factory.candidate.v1',
        }),
        if (current && row['final'] == null) ...[
          if (row['review'] == null &&
              reports.differentPeople(name, row['author'])) ...[
            _choice(
              'Documents and both manuals confirm',
              'endorse',
              key,
              reason,
            ),
            _choice('Refusal', 'reject', key, reason),
          ],
          if (admin) ...[
            _choice('Changes requested', 'rework', key, reason),
            _choice('Stop', 'stop', key, reason),
            if (state['ready'] == true &&
                reports.differentPeople(name, row['review']['actor']))
              _choice('Documenting the release', 'release', key, reason),
          ],
        ],
      ],
    ];
    var status = current
        ? (row['final']?['decision'] ?? 'Draft')
        : 'No current proposal';
    if (current &&
        row['final'] != null &&
        !const DeepCollectionEquality().equals(
          row['final']['assessment'],
          state,
        ))
      status = 'Historical · Supporting documents modified';
    final platforms = state['platforms'] ?? [];
    final summary = {
      'commit': head,
      'status': status,
      'platforms': platforms,
      'delta': state['delta'],
    };
    return [
      _report(
        'General decision · $status',
        operator ? {...summary, 'record': row, 'assessment': state} : summary,
        [
          head ?? 'Linking project',
          'Decisions shall not trigger publication.',
          "Obstacles · ${(state['blockers'] ?? []).take(12).join(', ')}",
          "Minutes to phase 500 · ${state['delta'] == null ? 'Not comparable' : _literal(state['delta'])}",
        ],
        actions: actions,
      ),
      for (final platform in platforms)
        _card(platform['platform'], [
          platform['blockers'].isEmpty
              ? 'Platform evidence complete'
              : platform['blockers'].join(', '),
        ]),
      if (operator)
        for (final record in (await all('decision_archive')).take(10))
          _report("Protocol · ${record['final']['decision']}", record, [
            record['candidate']['commit'],
            record['final']['reason'],
          ]),
    ];
  }
}
