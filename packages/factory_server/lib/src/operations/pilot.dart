part of '../../factory_server.dart';

String pilotFingerprint(Object? data) => _digest(_canonical(data));

class Pilot {
  Pilot(this.app, {double Function()? clock})
    : campaign = Campaigns(app.board.projects),
      time = clock ?? _seconds;
  final Dashboard app;
  final Campaigns campaign;
  final double Function() time;
  static double _seconds() => DateTime.now().microsecondsSinceEpoch / 1000000;
  BoardStore get db => app.db;

  Future<RowData> observe(
    RowData item,
    Directory folder,
    PullRequestReader reader,
  ) async {
    final row = {
      ..._projectFields(item, [
        'project',
        'repository',
        'base',
        'branch',
        'scope',
        'after',
        'issue',
        'pr',
        'spec',
      ]),
      'status': 'no-pr',
    };
    RowData outcome(String code) => {...row, 'status': code};
    if (item['pr'] == null) return row;
    try {
      final pr = await reader(item);
      final head = pr['headRefOid'], spec = item['spec'];
      if (head is! String ||
          !RegExp(r'^[0-9a-f]{40}$').hasMatch(head) ||
          !campaign.matches(item, pr) ||
          pr['url'] !=
              'https://github.com/${item["repository"]}/pull/${item["pr"]}')
        return outcome('wrong-target');
      row.addAll({'head': head, 'draft': pr['isDraft'], 'state': pr['state']});
      if (!['OPEN', 'MERGED'].contains(pr['state'])) return outcome('closed');
      if (row['issue'] == null ||
          !RegExp(
            '^Refs #${row["issue"]}' + r'\s*$',
            caseSensitive: false,
            multiLine: true,
          ).hasMatch(pr['body']))
        return outcome('issue-required');
      if (spec == null ||
          !(pr['commits'] as List).any((c) => c['oid'] == spec) ||
          !(pr['files'] as List).any(
            (f) => f['path'] == 'docs/specs/${item["id"]}.md',
          ))
        return outcome('spec-required');
      if (head == spec)
        return outcome(pr['state'] == 'OPEN' ? 'spec-only' : 'premature-merge');
      if (pr['isDraft'] == true) return outcome('draft');
      Object? report;
      try {
        report = campaign.report(item, folder, pilot: true);
      } on FormatException catch (e) {
        if (e.message == 'Reports must be in the manifest folder')
          return outcome('invalid-report');
        rethrow;
      }
      final author = pr['author']['login'].toLowerCase();
      final reviews = (pr['reviews'] as List).where((r) {
        final login = r['author']['login'].toLowerCase();
        return login != author && !login.endsWith('[bot]');
      }).toList();
      final status = campaign.readiness(item, {
        ...pr,
        'state': 'OPEN',
        'reviews': reviews,
      }, report);
      row['status'] = status;
      if (status == 'ready-for-human') {
        final data = report as RowData;
        row['reportHash'] = pilotFingerprint(report);
        row['steps'] = data['steps'].length;
        if (item['type'].startsWith('flutter-')) {
          final coverage = data['coverage'];
          row['coverage'] = reportPercentage(
            coverage['covered'],
            coverage['total'],
          );
        }
        if (pr['state'] == 'MERGED') {
          final merged = DateTime.parse(pr['mergedAt']);
          if (!merged.isUtc) throw const FormatException();
          row['merged'] = merged.microsecondsSinceEpoch / 1000000;
        }
      }
      return row;
    } catch (_) {
      return outcome('unavailable');
    }
  }

  Future<void> _tables() async {
    for (final statement in _pilot) {
      await db.customStatement(statement);
    }
  }

  Future<RowData> refresh(
    File manifest, {
    PullRequestReader reader = Campaigns.fetch,
  }) async {
    final items = campaign.plan(manifest);
    final checked = time().floor();
    final rows = [
      for (final item in items) await observe(item, manifest.parent, reader),
    ];
    final data = {
      'id': items.first['id'],
      'contract': items.first['contract'],
      'projects': rows,
      'checked': checked,
      'binding': pilotFingerprint(items),
    };
    return db.write(() async {
      await _tables();
      await db.customStatement(
        'INSERT OR REPLACE INTO pilot_state VALUES(1,?)',
        [jsonEncode(data)],
      );
      return view(data);
    });
  }

  Future<RowData?> _latest(String binding) async => (await db.rows(
    'SELECT actor,verdict,reason,stamp FROM pilot_decisions WHERE binding=? ORDER BY id DESC LIMIT 1',
    [binding],
  )).firstOrNull;
  Future<RowData?> _saved() async {
    await _tables();
    final saved = (await db.rows('SELECT payload FROM pilot_state WHERE id=1'))
        .firstOrNull;
    return saved == null ? null : jsonDecode(saved['payload']) as RowData;
  }

  Future<RowData> view(RowData data) async {
    final age = time() - data['checked'];
    final done = <String, num>{}, rows = <RowData>[];
    for (final original in data['projects']) {
      final row = Map<String, dynamic>.from(original);
      final deps = (row['after'] as List).cast<String>();
      final pending = deps.whereNot(done.containsKey).toList();
      final specKey = pilotFingerprint([
        data['binding'],
        row['project'],
        row['spec'],
        {for (final dep in deps) dep: done[dep]},
      ]);
      final spec = await _latest(specKey);
      final finalKey = pilotFingerprint([
        specKey,
        row['head'],
        row['reportHash'],
        spec,
      ]);
      final approval = await _latest(finalKey);
      final merged = row['merged'];
      var status = row['status'];
      String? action;
      if (age < 0 || age >= 3600) {
        status = 'expired';
      } else if (pending.isNotEmpty) {
        status = row['state'] == 'MERGED' ? 'order-violation' : 'waiting';
      } else if (status == 'spec-only') {
        if (spec?['verdict'] == 'approve') {
          status = 'implementation';
        } else {
          action = 'spec';
        }
      } else if ([
        'draft',
        'review-required',
        'report-required',
        'ready-for-human',
      ].contains(status)) {
        if (spec?['verdict'] != 'approve') {
          status = 'spec-unapproved';
        } else if (status == 'ready-for-human') {
          if (merged != null && deps.any((dep) => done[dep]! >= merged)) {
            status = 'order-violation';
          } else if (approval?['verdict'] == 'approve') {
            if (merged == null) {
              status = 'awaiting-merge';
            } else if (approval!['stamp'] > merged) {
              status = 'premature-merge';
            } else {
              status = 'accepted';
              done[row['project']] = merged;
            }
          } else if (merged != null) {
            status = 'premature-merge';
          } else {
            action = 'accept';
          }
        }
      }
      final decision = action == 'spec' ? spec : approval;
      if (action != null && decision != null) status = decision['verdict'];
      row.addAll({
        'status': status,
        'waiting': pending,
        'action': action,
        'specDecision': spec,
        'decision': approval,
      });
      if (action != null) row['key'] = action == 'spec' ? specKey : finalKey;
      rows.add(row);
    }
    final result = <String, dynamic>{
      'id': data['id'],
      'contract': data['contract'],
      'checked': data['checked'],
      'projects': rows,
      'complete': rows.isNotEmpty && done.length == rows.length,
    };
    result['revision'] = pilotFingerprint(result);
    if (result['complete'])
      result['evidence'] = pilotFingerprint([data['binding'], rows]);
    return result;
  }

  Future<RowData> panel(RowData request, Future<RowData> Function() current) =>
      db.write(() async {
        final user = await current();
        final data = await _saved();
        if (data == null) return {'projects': [], 'complete': false};
        for (final item in data['projects']) {
          if (!app.board.projects.containsKey(item['project']) ||
              user['role'] != 'admin' &&
                  !user['projects'].contains(item['project']))
            throw const Denied();
        }
        final result = await view(data);
        if (request.length == 1 && request['action'] == 'list') return result;
        if (!['admin', 'operator'].contains(user['role'])) throw const Denied();
        if (request['revision'] != result['revision'])
          throw const Denied(409, 'stale');
        final row = (result['projects'] as List<RowData>).firstWhereOrNull(
          (r) => r['project'] == request['project'],
        );
        if (row == null ||
            row['action'] == null ||
            row['action'] != request['action'])
          throw const Denied();
        final verdict = request['verdict'], reason = request['reason'];
        if (!['approve', 'revise', 'stop'].contains(verdict) ||
            reason is! String ||
            reason.trim().isEmpty ||
            reason.trim().runes.length > 500)
          throw const FormatException('Reasons missing');
        await db.customStatement(
          'INSERT INTO pilot_decisions(binding,verdict,actor,reason,stamp) VALUES(?,?,?,?,?)',
          [row['key'], verdict, user['name'], reason.trim(), time().floor()],
        );
        await db.audit(
          user['name'],
          'pilot.${row["action"]}.$verdict',
          '${row["project"]}@${row["head"]}',
        );
        return view(data);
      });

  Future<String?> releaseProof(File manifest) async {
    final binding = pilotFingerprint(campaign.plan(manifest));
    return db.write(() async {
      final data = await _saved();
      return data == null || data['binding'] != binding
          ? null
          : (await view(data))['evidence'] as String?;
    });
  }
}
