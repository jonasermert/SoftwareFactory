part of '../../factory_server.dart';

/// Evaluate the manifest in its topological order, retaining the reviewed
/// predecessor bindings even if a successor's own revision did not change.
Stream<(RowData, String?, String, String)> campaignProgress(
  List<RowData> items,
  Map<String, RowData> rows,
  Set<String> allowed,
  Future<String?> Function(String) checkoutHead,
) async* {
  final complete = <String>{}, bindings = <String, String>{};
  for (final item in items) {
    final key = item['project'] as String;
    if (!allowed.contains(key)) continue;
    final deps = (item['after'] as List).cast<String>();
    final row = rows[key] ?? {}, head = await checkoutHead(key);
    var status = row['status'] ?? 'Detection missing';
    if (!allowed.containsAll(deps)) {
      status = 'Previous Previous post not released';
    } else if (!complete.containsAll(deps)) {
      status = 'Waiting for predecessors';
    } else if (!_present(head) || head != row['head']) {
      status = 'Commit missing or obsolete';
    } else if (status == 'accepted') {
      complete.add(key);
    } else if (['review-required', 'spec-unapproved'].contains(status)) {
      status = 'Review is missing';
    }
    final token = bindings[key] = _orderHash([
      item,
      row['head'],
      row['reportHash'],
      status,
      [for (final dep in deps) bindings[dep]],
    ]);
    yield (item, head, status as String, token);
  }
}

/// A missing or stale observation blocks all of its dependents.
Iterable<(RowData, RowData, List<String>)> pilotObservations(
  List<RowData> items,
  List<RowData> rows,
) sync* {
  final done = <String>{};
  for (final item in items) {
    final key = item['project'] as String;
    final row = rows.firstWhere(
      (r) => r['project'] == key,
      orElse: () => <String, dynamic>{},
    );
    final reasons = [
      if (!done.containsAll(item['after']))
        'Previous Previous posts not taken down',
      if (['issue', 'pr', 'base', 'branch'].any((k) => row[k] != item[k]) ||
          row['head'] != item['spec'])
        'Deviates from the manifest',
      if (_present(row['merged']) && row['head'] == item['spec'])
        'Only specification merged',
      if (!_present(row['reviews'])) 'Independent review is missing',
      if (!_present(row['regression']) || !_present(row['worker']))
        'Regression test or worker history missing',
    ];
    if (reasons.isEmpty) done.add(key);
    yield (item, row, reasons);
  }
}

extension _CampaignPanels on _OperationsPage {
  bool _visible(String key) =>
      app.board.projects.containsKey(key) &&
      (admin || actor['projects'].contains(key));

  Future<List<RowData>> coordination() async {
    final pilot = Pilot(app);
    final List<RowData> items;
    try {
      items = pilot.campaign.plan(_campaignFile('regression-pilot.yaml'));
    } on FormatException {
      return [
        _card('Manifest blocked', [
          'Cycle or invalid project. Checking project registers and dependencies.',
        ]),
      ];
    }
    final allowed = items
        .map((e) => e['project'] as String)
        .where(_visible)
        .toSet();
    final saved = await pilot._saved();
    final rows = <String, RowData>{
      if (saved != null && saved['binding'] == pilotFingerprint(items))
        for (final row in (await pilot.view(saved))['projects'])
          row['project']: row,
    };
    final edges = <String>[], cards = <RowData>[];
    var prepared = false;
    if (op != '') {
      requireRole();
      _allowed(op == 'prepare');
    }
    await for (final (item, head, status, token) in campaignProgress(
      items,
      rows,
      allowed,
      app.checkoutHead,
    )) {
      final key = item['project'] as String;
      final visible = (item['after'] as List)
          .cast<String>()
          .where(allowed.contains)
          .toList();
      edges.addAll(visible.map((d) => '$d → $key'));
      var task = await _Records(db, key).linked(token);
      final actions = <RowData>[];
      final ready = [
        'spec-only',
        'implementation',
        'ready-for-human',
        'revise',
      ].contains(status);
      if (ready && operator && task == null && project == key) {
        if (op == 'prepare' && ref == token) {
          task = await _link(
            token,
            'Pilot test · $key',
            'PR #${item["pr"]} · $head\n${item["scope"]}',
          );
          prepared = true;
        } else {
          actions.add(_button('Preparation of the test', 'prepare', token));
        }
      }
      cards.add(
        _card(
          '${cards.length + 1}. $key · $status',
          [
            "${item['branch']} → ${item['base']} · PR #${item['pr'] ?? '–'}",
            "Predecessors · ${visible.isEmpty ? '–' : visible.join(', ')}",
            "Revision · ${head ?? 'unknown'}",
            if (task != null) 'Task #$task',
            if (ready && project != key) 'Selecting this project',
          ],
          actions: actions,
          extra: {
            'url': item['pr'] == null
                ? null
                : 'https://github.com/${item["repository"]}/pull/${item["pr"]}',
          },
        ),
      );
    }
    _allowed(op == '' || prepared, 'Changes in the campaign status.');
    return [
      _card('Dependencies', edges.isEmpty ? ['No visible connections'] : edges),
      ...cards,
    ];
  }

  Future<List<RowData>> pilotRecord() async {
    _allowed(op == '');
    final data = jsonDecode(
      _campaignFile('pilot-observation.json').readAsStringSync(),
    );
    final items = Pilot(app).campaign
        .plan(_campaignFile('regression-pilot.yaml'));
    final cards = <RowData>[];
    for (final (item, row, reasons) in pilotObservations(
      items,
      (data['rows'] as List).cast<RowData>(),
    )) {
      final key = item['project'] as String;
      if (!_visible(key)) continue;
      if (row.isEmpty) {
        cards.add(_card('$key · Deferred', ['Detection missing', ...reasons]));
        continue;
      }
      cards.add(
        _card(
          "$key · ${reasons.isEmpty ? 'Check separate release' : 'Deferred'}",
          [
            'GitHub-Beobachtung · ${data["asOf"]}',
            'Issue #${row["issue"]} · ${row["branch"]} → ${row["base"]}',
            row['head'],
            'Merge · ${row["merged"]}',
            ...reasons,
            row['intervention'],
            'Costs unknown · No warp run is taken',
          ],
          extra: {
            'url':
                'https://github.com/${item["repository"]}/pull/${item["pr"]}',
            'export': _prettyJSON.convert(row),
          },
        ),
      );
    }
    return cards;
  }
}
