part of '../../factory_server.dart';

RowData _button(
  String label,
  String op, [
  String ref = '',
  RowData fields = const {},
  RowData? fixed,
]) => {
  'label': label,
  'op': op,
  'ref': ref,
  'fields': fields,
  if (fixed != null) 'fixed': fixed,
};
RowData _card(
  String title,
  List<Object?> lines, {
  List<RowData> actions = const [],
  RowData extra = const {},
}) => {
  'title': title,
  'lines': lines.nonNulls.map((v) => v.toString()).toList(),
  'actions': actions,
  ...extra,
};
final _sectionsOps = {
  'queue': 'Queue',
  'timeline': 'Timeline',
  'budgets': 'Budgets',
  'stability': 'Test stability',
  'pr_quality': 'PR quality',
  'coordination': 'Campaign',
  'artifact_proof': 'Artifacts',
  'pilot_record': 'Pilot protocol',
  'stable_gate': '2.0 Stable',
  'ci_health': 'GitHub Actions',
  'evidence_matrix': 'Test matrix',
  'retry_plan': 'Repeat',
  'environment_diff': 'Test environments',
  'reproduction': 'Re-adjusting errors',
  'machines': 'Testing machines',
  'pairing': 'Compounds',
  'scheduling': 'Allocations',
  'isolated_check': 'Computer results',
  'recovery': 'Restarting',
  'starters': 'Project templates',
  ..._extensionPages,
  ...reports.reportGroups,
  'merge_view': 'PR reconciliation',
  'project_stats': 'Project portfolio',
  'rehearsal': 'General sample',
  'flutter_scan': 'Testing the Flutter project',
  'phase_review': _proofSections['phase_review']!,
  for (final e in lab.labGroups.entries)
    'lab${e.key}': '${e.key}–${e.key + 9} · ${e.value}',
  'phase_overview': _proofSections['phase_overview']!,
  'final_decision': 'General decision',
  for (final name in reports.acceptancePacks.keys) name: _proofSections[name]!,
};

/// Areas that document how Software Factory was built, or that try something
/// out. The dashboard keeps them apart from the areas for daily work.
bool isExperiment(String page) =>
    page.startsWith('lab') ||
    _proofSections.containsKey(page) ||
    (_extensionPages.containsKey(page) &&
        !const ['p90', 'p92', 'p94', 'p96'].contains(page)) ||
    const [
      'coordination',
      'pilot_record',
      'stable_gate',
      'rehearsal',
      'final_decision',
    ].contains(page);

class Operations {
  Operations(this.app);
  final Dashboard app;
  final _running = <String, Future<void>>{};
  bool _closed = false;
  Future<void> close() async {
    _closed = true;
    await Future.wait(_running.values.toList());
  }

  Future<void> recover() => _recoverBoard(app.db);

  Future<void> _execute(_Jobs records, String id, Directory root) async {
    while (true) {
      final step = await app.db.write(() async {
        final job = await records.get('run', id);
        if (job == null || !['running', 'cancelling'].contains(job['state']))
          return null;
        final check = (job['checks'] as List).firstWhereOrNull(
          (k) => !job['results'].containsKey(k),
        );
        if (job['state'] == 'cancelling' || check == null) {
          await records.finish(
            job,
            job['state'] == 'cancelling' ? 'cancelled' : 'passed',
          );
          return null;
        }
        job.addAll({'active': check, 'stepStart': _epoch()});
        await records.record(job);
        return (job['head'] as String, check as String);
      });
      if (step == null) return;
      final ok = await gitCheck(root, step.$1, step.$2);
      await app.db.write(() async {
        final job = await records.get('run', id);
        if (job == null || !['running', 'cancelling'].contains(job['state']))
          return;
        job['results'][step.$2] = {
          'start': job['stepStart'],
          'end': _epoch(),
          'ok': ok,
        };
        job.remove('active');
        await records.record(job);
        if (!ok || job['state'] == 'cancelling')
          await records.finish(
            job,
            job['state'] == 'cancelling' ? 'cancelled' : 'failed',
          );
      });
    }
  }

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() current,
  ) async {
    void Function()? startWorker;
    final incoming = await _readObservation(app, data, current);
    (String, Directory)? launch;
    final result = await app.db.write(() async {
      final actor = await current();
      if (_closed) throw const Denied();
      final admin = actor['role'] == 'admin';
      final keys = app.board.projects.keys
          .where(
            (k) =>
                app.board.projects[k]!['available'] != false &&
                (admin || actor['projects'].contains(k)),
          )
          .sorted();
      // The unfiltered approval center explicitly sends an empty project.
      final selected = data['project'];
      final key = selected == null || selected == ''
          ? (keys.contains('softwarefactory')
                ? 'softwarefactory'
                : keys.firstOrNull)
          : selected;
      if (!keys.contains(key)) throw const Denied();
      final page = data['page'] ?? 'queue';
      _allowed(_sectionsOps.containsKey(page));
      final op = data['op'] ?? '',
          ref = data['ref'] ?? '',
          fields = data['fields'] ?? <String, dynamic>{},
          cursor = data['cursor'] ?? 0;
      _allowed(
        op is String &&
            ref is String &&
            fields is RowData &&
            fields.values.every((v) => v is String) &&
            cursor is int &&
            cursor >= 0,
      );
      final panel = _OperationsPage(app, key, actor, op, ref, fields, cursor)
        ..incoming = incoming
        ..reauthorize = current;
      try {
        if ([
          'queue',
          'machines',
          'budgets',
          'isolated_check',
          'scheduling',
          'recovery',
        ].contains(page))
          await panel.expire(app.access.now());
        final cards = (await panel.render(page)).toList();
        const guidance = {
          'p96': 0,
          'p86': 1,
          'machines': 2,
          'pairing': 2,
          'queue': 3,
          'p88': 4,
          'p91': 5,
          'p92': 5,
          'p94': 6,
          'p95': 6,
          'recovery': 6,
        };
        final index = guidance[page];
        if (index != null) {
          final step = _manualSteps[index],
              title = 'Manual · ${_manualSteps[index]}';
          if (page == 'queue' && cards.isNotEmpty) {
            cards.first['lines'] = [...cards.first['lines'], title];
            cards.first['url'] ??= _manual(step);
          } else {
            cards.add(_card(title, [], extra: {'url': _manual(step)}));
          }
        }
        launch = panel.launch;
        startWorker = panel.afterCommit;
        if (op != '')
          await app.db.audit(actor['name'], 'operations.$page', key);
        return <String, dynamic>{
          'project': key,
          'projects': keys,
          'sections': {
            for (final entry in _sectionsOps.entries)
              if (admin ||
                  ![
                    'pairing',
                    'stable_gate',
                    'artifact_proof',
                  ].contains(entry.key))
                if (key == 'softwarefactory' || entry.key != 'stable_gate')
                  entry.key: entry.value,
          },
          'experiments': _sectionsOps.keys.where(isExperiment).toList(),
          'cards': cards,
          'notice': '',
          'cursor': panel.cursor,
        };
      } on Denied {
        rethrow;
      } catch (_) {
        throw const Denied(400, 'Checking data or conditions.');
      }
    });
    startWorker?.call();
    if (launch case (final id, final root)) {
      final records = _Jobs(app, result['project']);
      _running[id] = _execute(records, id, root)
          .catchError((Object error) async {
            await app.db.write(() async {
              final job = await records.get('run', id);
              if (job != null &&
                  ['running', 'cancelling'].contains(job['state'])) {
                job.addAll({
                  'state': 'interrupted',
                  'reason': 'Process ended. Check the result manually.',
                });
                await records.record(job);
              }
            });
          })
          .whenComplete(() {
            _running.remove(id);
          });
    }
    return result;
  }
}

class _OperationsPage extends _Jobs {
  _OperationsPage(
    super.app,
    super.project,
    this.actor,
    this.op,
    this.ref,
    this.fields,
    this.cursor,
  );
  final RowData actor, fields;
  final String op, ref;
  int cursor;
  RowData? incoming;
  Future<RowData> Function()? reauthorize;
  void Function()? afterCommit;
  (String, Directory)? launch;
  bool get admin => actor['role'] == 'admin';
  bool get operator => admin || actor['role'] == 'operator';
  int get now => app.access.now();
  void requireRole({bool adminOnly = false}) {
    if (adminOnly ? !admin : !operator) throw const Denied();
  }

  Future<List<RowData>> render(String page) => switch (page) {
    'queue' => queue(),
    'stable_gate' => stableGate(),
    'retry_plan' => retryPlan(),
    'environment_diff' => environmentDiff(),
    'reproduction' => reproduction(),
    'stability' => stability(),
    'pr_quality' => prQuality(),
    'ci_health' => ciHealth(),
    'coordination' => coordination(),
    'pilot_record' => pilotRecord(),
    'evidence_matrix' => evidencePanel(),
    'artifact_proof' => artifactProof(),
    'machines' => machines(),
    'pairing' => pairing(),
    'scheduling' => scheduling(),
    'budgets' => budgets(),
    'timeline' => timeline(),
    'isolated_check' => isolated(),
    'recovery' => recovery(),
    'merge_view' => extensionPanel(page),
    'project_stats' => extensionPanel(page),
    'rehearsal' => extensionPanel(page),
    'final_decision' => decisionPanel(),
    String name when _proofSections.containsKey(name) => proofPanel(name),
    'starters' => starters(),
    'flutter_scan' => scanFlutter(),
    String name when name.startsWith('lab') && _sectionsOps.containsKey(name) =>
      labPanel(int.parse(name.substring(3))),
    String name when _extensionPages.containsKey(name) => extensionPanel(name),
    String name when reports.reportGroups.containsKey(name) => analysis(
      int.parse(name.substring(7)),
    ),
    _ => throw const Denied(400, 'Check input.'),
  };
  Future<List<RowData>> queue() async {
    if (op != '') {
      requireRole();
      if (op == 'enqueue') {
        final (doc, token) = await approved(int.parse(ref), actor);
        _allowed(fields['approval'] == token, 'Changes in status.');
        await enqueue(doc, token);
      } else {
        final job = (await get('run', ref))!;
        final state = job['state'];
        if (op == 'start' && ['waiting', 'blocked'].contains(state)) {
          try {
            await eligible(job, actor);
            final path = app.links()[project];
            _allowed(path != null, 'Local checkout missing.');
            final root = Directory(path!);
            final profile = await captureEnvironment(
              packageRoot(root, app.board.projects[project]!),
            );
            _allowed(
              (job['expectedProfile'] ?? profile['sha256']) ==
                  profile['sha256'],
              'Test environment modified.',
            );
            job['profile'] = profile;
            await reserve(job);
            job.addAll({'state': 'running', 'started': _epoch(), 'reason': ''});
            launch = (ref, root);
          } on Denied catch (e) {
            job.addAll({'state': 'blocked', 'reason': e.reason});
          }
          await record(job);
        } else if (op == 'cancel' &&
            ['waiting', 'blocked', 'running'].contains(state)) {
          if (state == 'running') {
            job['state'] = 'cancelling';
            await record(job);
          } else {
            await finish(job, 'cancelled');
          }
        } else if (op == 'close' &&
            state == 'interrupted' &&
            job['node'] == null) {
          final reason = fields['Reason'] as String;
          _allowed(reason.trim().isNotEmpty);
          job['reason'] = String.fromCharCodes(reason.runes.take(500));
          await finish(job, 'cancelled');
        } else if (!['start', 'cancel'].contains(op)) {
          throw const Denied(409, 'Changes in status.');
        }
      }
    }
    final jobs = await all('run');
    final cards = [
      _card('Local Git Exams', [
        'Commit, check file tree and void space. No build or push.',
      ]),
    ];
    if (operator) {
      for (final row in await db.rows(
        "SELECT DISTINCT t.id FROM tasks t JOIN order_decisions d ON d.task=t.id WHERE t.project=? AND d.stage='review' AND d.verdict='approve'",
        [project],
      )) {
        try {
          final (doc, token) = await approved(row['id'], actor);
          if (!jobs.any(
            (job) => job['sha'] == doc['sha256'] && !_present(job['parent']),
          )) {
            cards.add(
              _card(
                doc['title'],
                [doc['commit']],
                actions: [
                  _button('Queue', 'enqueue', '${row["id"]}', {}, {
                    'approval': token,
                  }),
                ],
              ),
            );
          }
        } on Denied {
          continue;
        }
      }
    }
    for (final job in jobs) {
      final id = job['id'], state = job['state'];
      cards.add(
        _card(
          '#${job["task"]} · v${job["version"]} · ${_jobStates[state]}',
          [
            id,
            job['head'],
            job['reason'],
            job['active'],
            job['checks'].join(' · '),
            ..._results(job),
          ],
          actions: [
            if (operator) ...[
              if (['waiting', 'blocked'].contains(state))
                _button('Start', 'start', id),
              if (['waiting', 'blocked', 'running'].contains(state))
                _button('Cancel', 'cancel', id),
              if (state == 'interrupted' && job['node'] == null)
                _button('Close as broken', 'close', id, {'Reason': ''}),
            ],
          ],
        ),
      );
    }
    return cards;
  }

  List<String> _results(RowData job) => [
    for (final e in (job['results'] as Map).entries)
      '${e.key} ${e.value["ok"] ? "✓" : "×"}',
  ];

  Future<List<RowData>> machines() async {
    if (op != '') {
      requireRole(adminOnly: true);
      final id = op == 'add' ? _identifier() : ref;
      final RowData node;
      if (op == 'add') {
        final caps = nodeCapabilities(jsonDecode(fields['Skills JSON']));
        node = {
          ...caps,
          'id': id,
          'name': _safeLabel(fields['Name']),
          'project': project,
          'verified': false,
          'seen': 0,
          'state': 'active',
          'free': caps['slots'],
        };
      } else {
        node = (await get('machine', id))!;
        _allowed(node['state'] != 'removed');
        switch (op) {
          case 'drain':
          case 'admit':
            node['drain'] = op == 'drain';
          case 'verify':
            if ((await get('pair', id))?['state'] == 'connected') {
              _allowed(
                now - node['seen'] >= 0 && now - node['seen'] < 300,
                'First request current feedback.',
              );
            } else {
              node['seen'] = now;
            }
            node['verified'] = true;
          case 'pause':
          case 'resume':
          case 'remove':
            node['state'] = const {
              'pause': 'paused',
              'resume': 'active',
              'remove': 'removed',
            }[op];
            if (op == 'remove') await erase('pair', id);
          default:
            throw const Denied(400, 'Check input.');
        }
      }
      await save('machine', id, node);
    }
    final cards = <RowData>[
      if (admin)
        _card(
          'Computer for $project',
          [],
          actions: [
            _button('Registration', 'add', '', {
              'Name': 'Pi',
              'Skills JSON': '{"os":"Linux","arch":"arm64","slots":1,"sdks":{"git":"2.45"},"actions":["commit","tree","whitespace"]}',
            }),
          ],
        ),
    ];
    final nodes = [
      for (final n in await all('machine'))
        if (n['state'] != 'removed')
          {
            for (final key in [
              'id',
              'project',
              'name',
              'os',
              'arch',
              'actions',
              'sdks',
              'free',
              'slots',
              'state',
              'seen',
              'verified',
              'loadPercent',
              'clockDelta',
              'overloaded',
              'drain',
            ])
              if (n.containsKey(key)) key: n[key],
          },
    ];
    for (final n in nodes) {
      final id = n['id'];
      cards.add(
        _card(
          '${n["name"]} · ${n["state"]}',
          [
            id,
            '${n["os"]} · ${n["arch"]}',
            'SDKs · ${jsonEncode(n["sdks"])}',
            n['actions'].join(', '),
            'Free · ${n["free"]} / ${n["slots"]}',
            n.containsKey('loadPercent')
                ? 'Last · ${n["loadPercent"]} %'
                : 'Last unknown',
            n.containsKey('clockDelta')
                ? 'Time difference in reception · ${n["clockDelta"]} s'
                : 'Time difference unknown',
            n['seen'] == 0
                ? 'No feedback yet'
                : DateTime.fromMillisecondsSinceEpoch(
                    n['seen'] * 1000,
                    isUtc: true,
                  ).toIso8601String().replaceFirst('.000Z', '+00:00'),
            ...nodeReasons(n, {
              'project': project,
              'actions': [],
              'sdks': {},
            }, now),
          ],
          actions: [
            if (admin) ...[
              _button('Confirming information', 'verify', id),
              n['drain'] == true
                  ? _button('Contracts shall be subject to', 'admit', id)
                  : _button('Leave to run-off', 'drain', id),
              n['state'] == 'active'
                  ? _button('Pause', 'pause', id)
                  : _button('Resume', 'resume', id),
              _button('Remove', 'remove', id),
            ],
          ],
        ),
      );
    }
    for (final job in await all('run')) {
      final req = {
        'project': project,
        'actions': job['checks'],
        'sdks': {'git': ''},
        'run': job['id'],
      };
      cards.add(
        _card(
          'Eligibility · ${job["id"]}',
          [
            for (final n in nodes)
              '${n["name"]} · ${nodeReasons(n, req, now).isEmpty ? "eligible" : nodeReasons(n, req, now).join(", ")}',
          ],
          extra: {
            'export': const JsonEncoder.withIndent('  ')
                .convert({'request': req, 'nodes': nodes}),
          },
        ),
      );
    }
    return cards;
  }

  Future<List<RowData>> pairing() async {
    requireRole(adminOnly: true);
    final cards = <RowData>[];
    if (op != '') {
      final pair = await get('pair', ref);
      if (op == 'invite') {
        _allowed((await get('machine', ref))?['state'] == 'active');
        _allowed(
          !['connected', 'pending'].contains(pair?['state']),
          'Previous connection first revoked.',
        );
        final code = _secret();
        await save('pair', ref, {
          'state': 'invited',
          'invitation': _digest(code),
          'expires': now + 180,
        });
        cards.add(
          _card('Unique code · 3 Minutes', [
            'Only transferred via a protected channel to your own computer.',
            code,
          ]),
        );
      } else {
        _allowed(pair != null);
        if (op == 'confirm') {
          _allowed(
            pair!['state'] == 'pending' &&
                pair['expires'] > now &&
                pair['mark'] == fields['mark'],
          );
          pair['state'] = 'connected';
          await save('pair', ref, pair);
        } else if (op == 'revoke') {
          await save('pair', ref, {'state': 'revoked'});
        } else {
          throw const Denied();
        }
      }
      await db.audit(actor['name'], 'node.$op', '$project/$ref');
    }
    for (final n in await all('machine')) {
      if (n['state'] == 'removed') continue;
      final id = n['id'], pair = await get('pair', n['id']);
      var state = pair?['state'] ?? 'offline';
      if (['pending', 'invited'].contains(state) && now >= pair!['expires'])
        state = 'expired';
      final events = await db.rows(
        "SELECT created,action FROM audit WHERE target=? AND action LIKE 'node.%' ORDER BY id DESC LIMIT 10",
        ['$project/$id'],
      );
      cards.add(
        _card(
          '${n["name"]} · $state',
          [
            id,
            if (state == 'pending') 'Fingerprint · ${pair!["mark"]}',
            for (final event in events)
              '${event["created"]} UTC · ${event["action"]}',
          ],
          actions: [
            if (['offline', 'revoked', 'invited'].contains(state))
              _button('Create an invitation', 'invite', id),
            if (state == 'pending')
              _button('Confirming fingerprint', 'confirm', id, {}, {
                'mark': pair!['mark'],
              }),
            if (!['offline', 'revoked'].contains(state))
              _button('Revoke', 'revoke', id),
          ],
        ),
      );
    }
    return cards;
  }
}

Future<void> _recoverBoard(BoardStore db) => db.write(() async {
  for (final row in await db.rows(
    "SELECT project,body FROM operations WHERE kind='run'",
  )) {
    final job = jsonDecode(row['body']) as RowData;
    if (['running', 'cancelling'].contains(job['state'])) {
      job.addAll({
        'state': 'interrupted',
        'reason': 'Process ended. Check the result manually.',
      });
      await _Records(db, row['project']).record(job);
    }
  }
});
