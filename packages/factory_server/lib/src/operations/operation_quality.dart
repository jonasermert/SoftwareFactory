part of '../../factory_server.dart';

extension _ComparableRuns on _Records {
  Future<Map<String, RowData>> series() async {
    final grouped = <String, RowData>{};
    for (final row in await all('test')) {
      if (!['passed', 'failed'].contains(row['result'])) continue;
      final key = _projectFields(row, ['test', 'commit', 'platform', 'sdk']);
      final token = _orderHash(key.values.toList());
      final item = grouped.putIfAbsent(
        token,
        () => {...key, 'hits': <String, String>{}},
      );
      item['hits'][row['run']] = row['result'];
    }
    grouped.removeWhere((_, item) {
      final hits = (item['hits'] as Map).values;
      final failures = hits.where((status) => status == 'failed').length;
      item['failures'] = failures;
      item['unstable'] = failures < hits.length;
      return hits.length < 2 || failures == 0;
    });
    return grouped;
  }

  // Legacy operations stores linked task IDs as JSON integers.
  Future<int?> linked(String token) async {
    final row = (await db.rows(
      "SELECT body FROM operations WHERE project=? AND kind='linked' AND id=?",
      [project, token],
    )).firstOrNull;
    return row == null ? null : jsonDecode(row['body']) as int;
  }
}

extension _QualityPanels on _OperationsPage {
  Future<int> _link(String token, String title, String description) async {
    requireRole();
    final previous = await linked(token);
    if (previous != null) return previous;
    final details = {
      ..._defaults,
      'description': String.fromCharCodes(description.runes.take(6000)),
    };
    _validate(details, app.board.agents);
    await db.customStatement(
      'INSERT INTO tasks(project,title,details) VALUES(?,?,?)',
      [
        project,
        String.fromCharCodes(title.runes.take(140)),
        jsonEncode(details),
      ],
    );
    final id =
        (await db.rows('SELECT last_insert_rowid() AS id')).single['id'] as int;
    await db.customStatement(
      "INSERT INTO task_events(task,kind,message) VALUES(?,'created',?)",
      [id, 'Operations · $token'],
    );
    await db.customStatement("INSERT INTO operations VALUES(?,'linked',?,?)", [
      project,
      token,
      jsonEncode(id),
    ]);
    return id;
  }

  Future<List<RowData>> stability() async {
    if (op != '') requireRole();
    _allowed(['', 'import', 'preview', 'create'].contains(op));
    if (op == 'import') {
      final raw = jsonDecode(fields['Test series JSON']) as List;
      _allowed(raw.isNotEmpty && raw.length <= 200);
      for (final entry in raw) {
        _allowed(
          [
            'passed',
            'failed',
            'cancelled',
            'incomplete',
          ].contains(entry['result']),
        );
        _sha(entry['commit']);
        final row = {
          for (final key in ['test', 'platform', 'sdk', 'run', 'result'])
            key: _safeLabel(entry[key]),
          'commit': entry['commit'] as String,
        };
        final id = _orderHash([
          for (final key in ['test', 'run', 'sdk', 'platform', 'commit'])
            row[key],
        ]);
        final previous = await get('test', id);
        _allowed(
          previous == null || const MapEquality().equals(previous, row),
          'Objection in the same run ID.',
        );
        await save('test', id, row);
      }
    }
    final groups = await series();
    final cards = [
      if (operator)
        _card(
          'Reading the results',
          [
            'Only complete individual results count. For each test and run exactly one result.',
          ],
          actions: [
            _button('Import', 'import', '', {
              'Test series JSON': 'List according to docs/history/phases/phase-55.md',
            }),
          ],
        ),
      if (groups.isEmpty) _card('No comparable series of errors', []),
    ];
    for (final entry in groups.entries) {
      final id = entry.key, item = entry.value, hits = item['hits'] as Map;
      final title =
          "${item['unstable'] ? 'Potentially unstable' : 'Recurrent error'} · ${item['test']}";
      final lines = <String>[
        item['commit'],
        "${item['platform']} · ${item['sdk']}",
        "${item['failures']} Error in ${hits.length} Runs",
        for (final hit in hits.entries) '${hit.key} · ${hit.value}',
      ];
      final actions = <RowData>[];
      if (op == 'create' && ref == id) {
        _allowed(fields['preview'] == _orderHash(item), 'Series modified.');
        await _link(id, title, lines.join('\n'));
      }
      final task = await linked(id);
      if (task != null) {
        lines.add('Linked task #$task');
      } else if (operator) {
        if (op == 'preview' && ref == id) {
          lines.add(
            'Preview · Taking titles and references into a local task?',
          );
          actions.add(
            _button('Creating a task', 'create', id, {}, {
              'preview': _orderHash(item),
            }),
          );
        } else {
          actions.add(_button('Preparing the task', 'preview', id));
        }
      }
      cards.add(_card(title, lines, actions: actions));
    }
    return cards;
  }

  RowData _measurement(RowData item) {
    final coverage = item['coverage'], findings = item['findings'];
    _allowed(
      coverage == null || coverage is num && coverage >= 0 && coverage <= 100,
    );
    _sha(item['commit']);
    return {
      'commit': item['commit'],
      'environment': _safeLabel(item['environment']),
      'coverage': coverage,
      'findings': findings == null
          ? null
          : (findings as List).map(_safeLabel).toSet().sorted(),
      'run': _safeLabel(item['run']),
    };
  }

  Future<List<RowData>> prQuality() async {
    if (op == 'read') {
      requireRole(adminOnly: true);
      _allowed(await get('pr', ref) != null && incoming != null);
      await save('prRemote', ref, incoming!);
    } else if (op != '') {
      requireRole();
      _allowed(op == 'compare');
      final data = jsonDecode(fields['Measurements JSON']);
      final number = data['number'];
      _allowed(number is int && number > 0 && number < 10000000000);
      await save('pr', '$number', {
        'number': number,
        'base': _measurement(data['base']),
        'head': _measurement(data['head']),
      });
    }
    final reports = await quality(
      app.board.projects[project]!['repository'],
      await app.checkoutHead(project),
      null,
    );
    if (admin) {
      for (final row in reports) {
        row['actions'] = [
          _button(
            'Compare Base and Head with GitHub',
            'read',
            row['url'].split('/').last,
          ),
        ];
      }
    }
    return [
      if (operator)
        _card(
          'Measurements for a Pull Request',
          ['Current head is the commit of the associated checkout.'],
          actions: [
            _button('Comparisons', 'compare', '', {
              'Measurements JSON': 'number, base, head',
            }),
          ],
        ),
      ...reports,
    ];
  }
}
