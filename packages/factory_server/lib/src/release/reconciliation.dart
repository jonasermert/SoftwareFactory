part of '../../factory_server.dart';

/// Read both PR snapshots outside the write transaction. Treat any change,
/// including a changed base SHA, as an inconsistent observation.
Future<RowData> observePull(
  GitHubReader read,
  String repo,
  int number,
  int Function() clock,
) async {
  _evidence(validRepository(repo) && number > 0);
  Future<RowData> snapshot() async {
    final pr = await read('repos/$repo/pulls/$number') as RowData;
    _evidence(
      pr['number'] == number &&
          pr['base']['repo']['full_name'] == repo &&
          pr['base']['ref'] is String &&
          pr['merged'] is bool &&
          pr['draft'] is bool &&
          pr['state'] is String,
    );
    for (final key in ['base', 'head']) {
      _sha(pr[key]['sha']);
    }
    return {
      'head': pr['head']['sha'],
      'branch': pr['base']['ref'],
      'base': pr['base']['sha'],
      'merged': pr['merged'],
      'draft': pr['draft'],
      'state': pr['state'],
    };
  }

  final before = await snapshot();
  final checks = await read(
    "repos/$repo/commits/${before['head']}/check-runs?per_page=100",
  ) as RowData;
  final runs = checks['check_runs'] as List;
  _evidence(
    runs.length <= 100 &&
        checks['total_count'] is int &&
        checks['total_count'] >= runs.length,
  );
  final outcomes = <String, List<String?>>{};
  for (final run in runs) {
    _evidence(run['head_sha'] == before['head'] && _filled(run['name']));
    (outcomes[run['name']] ??= []).add(
      run['status'] == 'completed' ? run['conclusion'] : 'pending',
    );
  }
  _evidence(const MapEquality().equals(before, await snapshot()));
  return {
    ...before,
    'repo': repo,
    'number': number,
    'at': clock(),
    'checks': outcomes,
    'partial': runs.length != checks['total_count'],
  };
}

List<String> comparePull(
  RowData row,
  String head,
  String target,
  List<String> checks,
) {
  _sha(head);
  _allowed(
    target.isNotEmpty &&
        checks.isNotEmpty &&
        checks.length <= 30 &&
        checks.every((v) => v.isNotEmpty && v.runes.length <= 180),
  );
  return [
    if (row['head'] != head) 'Head modified',
    if (row['branch'] != target) 'Objective modified',
    if (row['draft'] || row['state'] != 'open' || row['merged'])
      'Design or closed',
    if (row['partial']) 'Incomplete checklist',
    for (final name in checks)
      if (!const ListEquality().equals(row['checks'][name], ['success'])) name,
  ];
}

extension _Reconciliation on _OperationsPage {
  Future<List<RowData>> mergeView() async {
    if (op.isNotEmpty) {
      requireRole(adminOnly: true);
      final row = incoming;
      _allowed(
        op == 'read' &&
            row != null &&
            row['error'] == null &&
            row['repo'] == app.board.projects[project]!['repository'] &&
            (app.desktopMode || app.github.enabled(project)),
      );
      final list = (fields['Checks'] as String)
          .split(',')
          .map((v) => v.trim())
          .toList();
      final plan = {
        'head': fields['Head'],
        'branch': fields['Target'],
        'checks': list,
      };
      final problems = comparePull(
        row!,
        fields['Head'],
        fields['Target'],
        list,
      );
      await save('merge_observation', "${row['number']}", {
        ...row,
        'plan': plan,
        'issues': problems,
      });
    }
    final cards = [
      _card(
        'Compare PR with GitHub',
        ['Instantaneous snapshot · maximal 100 Check runs · No merge release'],
        actions: [
          if (admin)
            _choice('Retrieve status', 'read', '', {
              'PR': '42',
              'Head': '40 Hex marker',
              'Target': 'main',
              'Checks': 'test, build',
            }),
        ],
      ),
    ];
    for (final row in (await all('merge_observation')).take(50)) {
      cards.add({
        ..._report(
          "PR #${row['number']} · ${row['issues'].isEmpty ? 'The plan is in accordance' : 'Derogation'}",
          row,
          [
            row['head'],
            row['branch'],
            row['merged'] ? 'Merged' : row['state'],
            ...row['issues'],
          ],
        ),
        'url': "https://github.com/${row['repo']}/pull/${row['number']}",
      });
    }
    return cards;
  }

  Future<List<RowData>> projectStats() async {
    _allowed(op.isEmpty);
    final rows = {
      for (final entry in app.board.projects.entries)
        if (entry.value['available'] != false && _visible(entry.key))
          entry.key: {'runs': 0, 'reports': 0, 'pulls': 0},
    };
    const types = {
      'run': 'runs',
      'lab': 'reports',
      'merge_observation': 'pulls',
    };
    for (final v in await db.rows(
      "SELECT project,kind,COUNT(*) AS n FROM operations WHERE kind IN ('run','lab','merge_observation') GROUP BY project,kind",
    )) {
      rows[v['project']]?[types[v['kind']]!] = v['n'];
    }
    final total = rows.values.map((v) => v['runs']!).sum;
    return [
      _report('Project portfolio', rows, [
        '${rows.length} visible projects',
        '$total Order runs',
      ]),
      for (final key in rows.keys.sorted())
        _card(key, [
          "${rows[key]!['reports']} Stages with stored reports",
          "${rows[key]!['runs']} Runs · ${rows[key]!['pulls']} Matched pull requests",
        ]),
    ];
  }

  Future<List<RowData>> rehearsalReview() async {
    final head = app.links().containsKey(project)
        ? await app.checkoutHead(project)
        : null;
    final String name = actor['name'];
    RowData row = await get('rehearsal', 'latest') ?? {};
    String token() => _orderHash([head, row]);
    bool independent() =>
        row['author'] is String &&
        name.toLowerCase() != row['author'].toLowerCase();
    String value(String key, int max) {
      final v = (fields[key] as String).trim();
      _allowed(
        v.isNotEmpty &&
            v.runes.length <= max &&
            !RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true).hasMatch(v),
      );
      return v;
    }

    if (op.isNotEmpty) {
      _allowed(head != null && ref == token(), 'Changes in status.');
      final hash = value('SHA256', 64), note = value('Finding', 400);
      _allowed(RegExp(r'^[a-f0-9]{64}$').hasMatch(hash));
      if (op == 'submit') {
        row = {
          'commit': head,
          'sha256': hash,
          'author': name,
          'time': now,
          'note': note,
          'reference': value('Evidence', 200),
        };
      } else {
        _allowed(
          ['accept', 'reject'].contains(op) &&
              row['commit'] == head &&
              hash == row['sha256'] &&
              row['review'] == null &&
              independent(),
        );
        row['review'] = {
          'actor': name,
          'time': now,
          'accepted': op == 'accept',
          'note': note,
        };
      }
      await keepVersion('rehearsal_history', row);
      await save('rehearsal', 'latest', row);
    }
    final current = head != null && row['commit'] == head;
    final review = row['review'];
    final status = !current
        ? 'No current package'
        : review == null
        ? 'Cross-check open'
        : review['accepted']
        ? 'Confirmed'
        : 'Changes requested';
    const inputs = {'SHA256': '', 'Finding': ''};
    return [
      _report(
        'General sample · $status',
        operator ? row : {'current': current},
        [
          head,
          'Check the package locally with verify. Remaining deficiencies in the findings.',
          if (operator) ...[
            row['reference'],
            row['sha256'],
            row['note'],
            review?['note'],
          ],
        ],
        actions: [
          if (head != null && operator) ...[
            _choice('Submitting package', 'submit', token(), {
              'SHA256': '',
              'Evidence': '',
              'Finding': '',
            }),
            if (current && review == null && independent()) ...[
              _choice('Confirming test', 'accept', token(), inputs),
              _choice('Request for reworking', 'reject', token(), inputs),
            ],
          ],
        ],
      ),
    ];
  }
}
