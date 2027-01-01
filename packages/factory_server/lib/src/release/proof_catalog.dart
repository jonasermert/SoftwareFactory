part of '../../factory_server.dart';

final _proofSections = {
  'phase_review': 'Evidence 208–500',
  'phase_overview': 'Demonstration summary up to 1000',
  for (final e in reports.acceptancePacks.entries)
    e.key: e.value['title'] as String,
};

extension _ProofCatalog on _OperationsPage {
  Future<String?> _proofHead() => app.links().containsKey(project)
      ? app.checkoutHead(project)
      : Future.value(null);
  String _field(String key, int max, {bool multiline = false}) {
    final value = (fields[key] as String).trim();
    final plain = multiline ? value.replaceAll(RegExp(r'[\r\n]'), '') : value;
    _allowed(
      value.isNotEmpty &&
          value.runes.length <= max &&
          !RegExp(
            r'[\p{C}\p{Z}]',
            unicode: true,
          ).hasMatch(plain.replaceAll(' ', '')),
    );
    return value;
  }

  /// Proof histories are JSON arrays. Keep them distinct from individual
  /// records such as decisions or rehearsal observations.
  Future<Map<int, List<RowData>>> _histories(String kind) async {
    final result = <int, List<RowData>>{};
    for (final row in await db.rows(
      'SELECT id,body FROM operations WHERE project=? AND kind=? ORDER BY rowid DESC',
      [project, kind],
    )) {
      final history = (jsonDecode(row['body']) as List).cast<RowData>();
      if (history.isEmpty) continue;
      final int n = history.first['phase'];
      _allowed(row['id'] == '$n' && history.every((r) => r['phase'] == n));
      result[n] = history;
    }
    return result;
  }

  Future<Map<int, RowData>> _latestProofs() async {
    final rows = <int, RowData>{};
    for (final name in [...reports.acceptancePacks.keys, 'phase_review']) {
      for (final e in (await _histories(name)).entries) {
        _allowed(!rows.containsKey(e.key));
        rows[e.key] = e.value.first;
      }
    }
    return rows;
  }

  Future<List<RowData>> proofPanel(String page) async {
    if (op.isNotEmpty) requireRole();
    final head = await _proofHead(), stamp = now;
    if (page == 'phase_review') return _phaseReviewPanel(head, stamp);
    if (page == 'phase_overview') return _overviewPanel(head, stamp);
    final items = (reports.acceptancePacks[page]!['cases'] as List)
        .cast<RowData>();
    final histories = await _histories(page);
    final name = actor['name'];
    if (op.isNotEmpty) {
      _allowed(
        ['record', 'verify', 'reject'].contains(op) &&
            head != null &&
            head == fields['commit'],
      );
      final item = items.singleWhere((r) => "${r['phase']}" == ref);
      final int n = item['phase'];
      final history = histories[n] ?? <RowData>[];
      _allowed(
        fields['version'] == _orderHash([item, history]),
        'Changes in status.',
      );
      if (op == 'record') {
        final observations = [
          for (var i = 1; i <= item['checks'].length; i++)
            _field('Check $i', 300),
        ];
        history.insert(0, {
          'phase': n,
          'issue': item['issue'],
          'commit': head,
          'contract': _orderHash(item),
          'author': name,
          'time': stamp,
          'environment': _field('Environment', 120),
          'reference': _field('Evidence', 200),
          'observations': observations,
        });
      } else {
        _allowed(history.isNotEmpty);
        final row = history.first;
        _allowed(
          row['commit'] == head &&
              row['contract'] == _orderHash(item) &&
              !row.containsKey('review') &&
              reports.differentPeople(row['author'], name),
        );
        row['review'] = {
          'actor': name,
          'time': stamp,
          'accepted': op == 'verify',
          'note': _field('Reason', 300),
        };
      }
      _allowed(await _proofHead() == head);
      histories[n] = history.take(5).toList();
      await save(page, ref, histories[n]!);
    }
    final statuses = <String, String>{};
    final cards = <RowData>[];
    for (final item in items) {
      final int n = item['phase'];
      final history = histories[n] ?? <RowData>[], row = history.firstOrNull;
      final status = row == null
          ? 'open'
          : head == null ||
                row['commit'] != head ||
                row['contract'] != _orderHash(item)
          ? 'Re-test'
          : !row.containsKey('review')
          ? 'Review pending'
          : row['review']['accepted']
          ? 'confirmed'
          : 'Changes requested';
      statuses['$n'] = status;
      final checks = item['checks'] as List;
      final actions = <RowData>[];
      if (head != null && operator) {
        final fixed = {
          'commit': head,
          'version': _orderHash([item, history]),
        };
        if (status == 'Review pending') {
          if (reports.differentPeople(name, row!['author'])) {
            actions.addAll([
              _choice('Confirm', 'verify', '$n', {'Reason': ''}, fixed),
              _choice('Return', 'reject', '$n', {'Reason': ''}, fixed),
            ]);
          }
        } else {
          actions.add(
            _choice('Submit observations', 'record', '$n', {
              'Environment': '',
              'Evidence': '',
              for (var i = 1; i <= checks.length; i++) 'Check $i': '',
            }, fixed),
          );
        }
      }
      cards.add({
        ..._report(
          "$n · ${item['title']} · $status",
          {'case': item, 'history': history},
          [
            for (final (i, s) in checks.indexed) '${i + 1}. $s',
            if (row != null) ...[
              row['author'],
              row['environment'],
              row['reference'],
              ...row['observations'],
              row['review']?['note'],
            ],
          ],
          actions: actions,
        ),
      });
    }
    final count = statuses.values.where((v) => v == 'confirmed').length;
    return [
      _report(
        'Bench test',
        {
          'project': project,
          'commit': head,
          'status': statuses,
          'release': null,
        },
        [
          '$count of ${items.length} confirmed',
          'Enter only cleaned observations. All project members can read it.',
          head ?? 'First Link a Working Copy.',
        ],
      ),
      ...cards,
    ];
  }

  Future<List<RowData>> _overviewPanel(String? head, int clock) async {
    _allowed(op.isEmpty);
    final data = reports.phaseOverview(
      project,
      head,
      clock,
      await _latestProofs(),
    );
    final entries = (data['entries'] as List).cast<RowData>();
    final cards = [
      _report(
        "Overview of evidence · ${data['counts']['verified'] ?? 0} of ${entries.length} verified",
        data,
        [
          head ?? 'Linking Project to Match the Commit.',
          'Only installed test areas. GitHub status and release remain separate.',
          'The export contains statuses and issue numbers without account names or free texts.',
        ],
      ),
    ];
    for (final e in groupBy(entries, (v) => v['section'] as String).entries) {
      final counts = groupBy(e.value, (v) => v['status'] as String);
      final next = e.value.firstWhereOrNull((v) => v['status'] != 'verified');
      cards.add(
        _card(
          e.key,
          [
            counts.keys
                .sorted()
                .map((s) => '${counts[s]!.length} $s')
                .join(' · '),
            next == null
                ? 'All entries checked'
                : "Next checkpoint · Phase ${next['phase']}",
          ],
        ),
      );
    }
    return cards;
  }

  Future<List<RowData>> _phaseReviewPanel(String? head, int clock) async {
    const kind = 'phase_review';
    final histories = await _histories(kind);
    final name = actor['name'];
    String input(String key, int max) => _field(key, max, multiline: true);
    if (op.isNotEmpty) {
      _allowed(
        head != null &&
            head == fields['commit'] &&
            ['submit', 'accept', 'reject'].contains(op),
      );
      final key = input('Phase', 3);
      final n = int.parse(key, radix: 10);
      _allowed(n >= 208 && n <= 500 && '$n' == key);
      final history = histories[n] ?? <RowData>[], row = history.firstOrNull;
      final state = reports.labStatus(row, head, clock);
      if (op == 'submit') {
        _allowed(
          !['Review pending', 'verified'].contains(state),
          'Already submitted or examined.',
        );
        history.insert(0, {
          'phase': n,
          'project': project,
          'commit': head,
          'author': name,
          'submitted': clock,
          'reference': input('Evidence', 300),
          'result': input('Observation', 600),
          'scope': input('Environment', 120),
        });
      } else {
        _allowed(
          state == 'Review pending' && ref == _orderHash(row),
          'Submission modified.',
        );
        _allowed(
          reports.differentPeople(name, row!['author']),
          'Second account required.',
        );
        row['review'] = {
          'reviewer': name,
          'at': clock,
          'accepted': op == 'accept',
          'reason': input('Reason', 400),
        };
      }
      _allowed(await _proofHead() == head);
      histories[n] = history.take(10).toList();
      await save(kind, key, histories[n]!);
    }
    final statuses = {
      for (var n = 208; n <= 500; n++)
        n: reports.labStatus(histories[n]?.first, head, clock),
    };
    final gaps = reports.phasePriorities(statuses);
    final data = {
      'project': project,
      'commit': head,
      'asOf': clock,
      'status': {for (final e in statuses.entries) '${e.key}': e.value},
      'latest': {for (final e in histories.entries) '${e.key}': e.value.first},
      'priorities': gaps,
      'release': null,
    };
    final cards = [
      _report(
        'Evidence · ${statuses.length - gaps.length} of 293 verified',
        data,
        [
          head ?? 'Linking Project to Submit Evidence.',
          'Two accounts · 30 Days valid · No automatic release',
          'Enter only cleaned data. All project members can read the information.',
        ],
        actions: [
          if (operator && head != null)
            _choice(
              'Submit for check',
              'submit',
              '',
              {
                'Phase': '221',
                'Environment': 'Web, Chromium',
                'Evidence': 'Report identifier or checksum',
                'Observation': 'Tested procedure and result',
              },
              {'commit': head},
            ),
        ],
      ),
    ];
    if (gaps.isNotEmpty) {
      cards.add(
        _card(
          '501 · Risk-weighted exposure amount',
          [
            'P1 first · The complete list is in the export of proof.',
            for (final g in gaps.take(5))
              "P${g['priority']} · ${g['phase']} · ${g['topic']} · ${g['status']} · ${g['reason']}",
          ],
        ),
      );
    }
    for (final group in reports.reviewGroups) {
      final start = group['start'] as int, stop = group['stop'] as int;
      final todo = [
        for (var n = start; n < stop; n++)
          if (statuses[n] != 'verified') n,
      ];
      cards.add(
        _card("$start–${stop - 1} · ${group['title']}", [
          todo.isEmpty ? 'Verified' : "Open · ${todo.join(', ')}",
        ]),
      );
    }
    for (final n in histories.keys.sorted((a, b) => a.compareTo(b))) {
      final history = histories[n]!, row = history.first;
      cards.add(
        _report(
          '$n · ${statuses[n]}',
          history,
          [
            "${row['author']} · ${row['scope']}",
            row['reference'],
            row['result'],
            row['review']?['reason'],
          ],
          actions: [
            if (operator &&
                statuses[n] == 'Review pending' &&
                reports.differentPeople(name, row['author']))
              for (final action in [
                ('Confirming proof', 'accept'),
                ('Request for reworking', 'reject'),
              ])
                _choice(
                  action.$1,
                  action.$2,
                  _orderHash(row),
                  {'Reason': 'Record test result'},
                  {'Phase': '$n', 'commit': head},
                ),
          ],
        ),
      );
    }
    return cards;
  }
}
