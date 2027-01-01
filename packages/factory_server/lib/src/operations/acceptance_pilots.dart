part of '../../factory_server.dart';

bool _filled(dynamic text) => text is String && text.trim().isNotEmpty;
bool _completeRun(RowData metrics) {
  final base = metrics['base'], current = metrics['current'];
  return base['profile'] == current['profile'] &&
      base['warmup'] == current['warmup'] &&
      _metrics.every((key) {
        final a = base['metrics'][key], b = current['metrics'][key];
        return reports.populated(a) &&
            reports.populated(b) &&
            b['p95'] <= metrics['limits'][key];
      });
}

bool sdkPairReady(RowData? sdk) => ['base', 'target'].every((side) {
  final stages = sdk?[side];
  return stages is Map &&
      [
        'resolution',
        'analysis',
        'tests',
        if (stages.containsKey('build')) 'build',
      ].every((key) => stages[key] == 'passed');
});

extension _AcceptancePilots on _OperationsPage {
  Future<List<RowData>> flutterPilot() async {
    final head = app.links().containsKey(project)
        ? await app.checkoutHead(project)
        : null;
    if (head == null) return [_card('App commit missing', [])];
    if (app.board.projects[project]!['type'] != 'flutter-app')
      return [_card('Flutter app required', [])];
    final docs = (await latestOrders()).where((v) => v['commit'] == head);
    if (docs.isEmpty)
      return [
        _card('Current app job missing', [head]),
      ];
    final plan = await get('matrix', head);
    final jobs = <RowData?>[], devices = <RowData>[];
    for (final target in plan?['rows'] ?? []) {
      final job = await get(
        'deviceJob',
        _orderHash([head, plan!['test'], target]),
      );
      jobs.add(job);
      if (job?['state'] == 'passed' && job!['commit'] == head) {
        final device = await get('device', job['device']);
        if (device != null && _matchesDevice(target, device))
          devices.add(device);
      }
    }
    final baselines = (await all('baseline'))
        .where((v) => v['commit'] == head)
        .toList();
    final current = (await all('image'))
        .where((v) => v['commit'] == head)
        .toList();
    final metrics = (await all('metrics'))
        .where((v) => v['current']['head'] == head)
        .toList();
    final access = [
      for (final label in _profiles)
        [
          for (final key in ['keyboard', 'reader', 'layout'])
            await stored(key, head + label),
        ],
    ];
    final checks = {
      'Android detected': devices.any((d) => d['kind'] == 'Android'),
      'Multiple screen classes':
          devices.map((d) => d['screen']).toSet().length >= 2,
      'Matrix Complete': jobs.isNotEmpty && jobs.length == devices.length,
      'Image reference':
          current.isNotEmpty &&
          current.every(
            (v) => baselines.any(
              (b) => v.entries.every(
                (e) => const DeepCollectionEquality().equals(b[e.key], e.value),
              ),
            ),
          ),
      'Performance recorded': metrics.isNotEmpty && metrics.every(_completeRun),
      'Keyboard logged': access.every((a) => reports.populated(a[0])),
      'Layout without findings': access.every(
        (a) => a[2] is List && a[2].isEmpty,
      ),
      'Screen reader logged': access.every((a) => reports.populated(a[1])),
    };
    final evidence = _orderHash([metrics, current, baselines, access]);
    final cards = <RowData>[];
    var recorded = false;
    for (final doc in docs) {
      final owner = await app._author(doc['taskId'], doc['version']);
      final source = await sourceBinding(doc),
          questions = await unresolved(doc, []);
      final handoff = {
        'schema': 'factory.handoff.v1',
        'commit': head,
        'author': owner,
        'source': source,
        'order': doc['sha256'],
        'questions': questions,
        'events': await stored('handoff', source) ?? [],
      };
      final results = {
        ...checks,
        'Worker handovers':
            owner != null &&
            owner.isNotEmpty &&
            questions.isEmpty &&
            validateHandoff(handoff) == 4,
        'Independent decision':
            owner != null &&
            (await db.rows(
              "SELECT 1 FROM order_decisions WHERE task=? AND version=? AND sha=? AND head=? AND stage='review' AND verdict='approve' AND actor<>?",
              [doc['taskId'], doc['version'], doc['sha256'], head, owner],
            )).isNotEmpty,
      };
      final data = {
        'order': doc,
        'commit': head,
        'devices': jobs,
        'checks': results,
        'handoff': handoff,
        'evidence': evidence,
      };
      final token = _orderHash(data);
      const notes = {
        'DeviceEvidence': 'Reference',
        'Handoff': 'Evidence',
        'ImageComparison': 'Derogation and correction',
        'Assessment': 'Review with Restrictions',
      };
      if (op == 'record' && ref == token) {
        _allowed(
          notes.keys.every((k) => _filled(fields[k])) &&
              await app.checkoutHead(project) == head,
        );
        await keepVersion('flutterPilot', {
          'ref': token,
          'report': data,
          'commit': head,
          'complete': results.values.every((b) => b) && actor['name'] != owner,
          'actor': actor['name'],
          'at': now,
          'notes': fields,
        });
        recorded = true;
      }
      cards.add(
        _report(
          doc['title'],
          data,
          [
            head,
            for (final entry in results.entries)
              "${entry.key} · ${entry.value ? 'verified' : 'open'}",
            'Manually check physical device, worker handover, image deviation and independent review.',
          ],
          actions: [
            if (operator) _choice('Store observations', 'record', token, notes),
          ],
        ),
      );
      for (final row in await all('flutterPilot')) {
        if (row['ref'] == token)
          cards.add(
            _report("Observation · ${row['actor']}", row, [
              _literal(row['notes']),
            ]),
          );
      }
    }
    _allowed(op != 'record' || recorded);
    return cards;
  }

  Future<List<RowData>> _reviewsAt(String key, String head) async {
    final results = <RowData>[];
    for (final r in await db.rows(
      r'''
      SELECT d.task,d.version,d.actor,d.evidence FROM order_decisions d
        JOIN tasks t ON t.id=d.task JOIN work_orders w ON w.task=d.task AND w.version=d.version
      WHERE t.project=? AND d.head=? AND d.verdict='approve' AND d.stage='review'
        AND d.version=(SELECT max(version) FROM work_orders WHERE task=d.task)
        AND t.revision=json_extract(w.document,'$.taskRevision') AND d.sha=json_extract(w.document,'$.sha256')
    ''',
      [key, head],
    )) {
      final owner = await app._author(r['task'], r['version']);
      if (owner != null && owner != r['actor'] && _filled(r['evidence'])) {
        results.add({
          'task': r['task'],
          'version': r['version'],
          'proof': _orderHash(r),
        });
      }
    }
    return results;
  }

  Future<List<RowData>> packagePilot() async {
    final projects = await packageCatalog();
    final keys = {
      for (final e in api.packageLinks(projects))
        if (e['provider'] == project &&
            e['direct'] == true &&
            e['conflict'] != true)
          e['consumer'] as String,
    }.sorted();
    if (keys.length < 2) {
      _allowed(op.isEmpty);
      return [_card('Two distinct consumers required', keys)];
    }
    final String head = projects[project]!['commit'];
    final targets = {
      for (final key in keys) key: projects[key]!['commit'] as String,
    };
    final results = <String, RowData?>{}, cards = <RowData>[];
    for (final key in keys) {
      final result = await get(
        'consumer',
        _orderHash(_consumerPlan(projects, key, project)),
      );
      results[key] = result;
      cards.add(
        _report(key, result, [
          targets[key],
          result == null ? 'Missing or obsolete' : _literal(result),
        ]),
      );
    }
    final plans = [
      for (final v in await all('migration'))
        if (v['plan']['package'] == head &&
            const MapEquality().equals({
              for (final e in (v['plan']['targets'] as Map).entries)
                e.key: e.value['head'],
            }, targets))
          v,
    ];
    final reviews = <String, List<RowData>>{};
    final commits = {...targets, project: head};
    for (final e in commits.entries) {
      reviews[e.key] = await _reviewsAt(e.key, e.value);
    }
    final member = _packageMember(project);
    final diff = await get('api', head),
        sdk = await get('sdk', _sdkEvidenceKey(head, member));
    final data = {
      'commit': head,
      'consumers': targets,
      'results': results,
      'api': diff,
      'sdk': sdk,
      'plans': plans,
      'reviews': reviews,
    };
    final token = _orderHash(data);
    final valid =
        results.values.every(
          (r) => r?['base'] == 'passed' && r?['candidate'] == 'passed',
        ) &&
        (diff?['changes'] as List? ?? []).any(
          (v) => reports.populated(v['base']),
        ) &&
        (sdk?['directory'] ?? '.') == member &&
        (sdk?['commit'] ?? head) == head &&
        sdkPairReady(sdk) &&
        plans.isNotEmpty &&
        reviews.values.every((v) => v.isNotEmpty);
    if (op == 'record') {
      _allowed(
        ref == token &&
            valid &&
            _filled(fields['Review']) &&
            _filled(fields['Rollback']),
      );
      for (final e in commits.entries) {
        _allowed(await app.checkoutHead(e.key) == e.value);
      }
      await keepVersion('packagePilot', {
        'ref': token,
        'commit': head,
        'actor': actor['name'],
        'at': now,
        'notes': fields,
      });
    }
    cards.add(
      _report(
        'Package pilot',
        data,
        [
          head,
          valid
              ? 'Manual review pending'
              : 'Blocked · API, SDK, plan, reviews and tests',
          for (final e in reviews.entries)
            if (e.value.isEmpty) '${e.key} · Review is missing',
        ],
        actions: [
          if (valid && operator)
            _choice('Documentation of the review', 'record', token, {
              'Review': 'Independent auditing',
              'Rollback': 'Reference to the fallback test',
            }),
        ],
      ),
    );
    for (final row in await all('packagePilot')) {
      if (row['ref'] == token)
        cards.add(_report(row['actor'], row, [_literal(row['notes'])]));
    }
    return cards;
  }
}
