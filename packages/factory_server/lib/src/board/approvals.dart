part of '../../factory_server.dart';

class _Records {
  _Records(this.db, this.project);
  final BoardStore db;
  final String project;
  Future<List<RowData>> all(String kind) async => [
    for (final row in await db.rows(
      'SELECT body FROM operations WHERE project=? AND kind=? ORDER BY rowid DESC',
      [project, kind],
    ))
      jsonDecode(row['body']) as RowData,
  ];
  Future<RowData?> get(String kind, String id) async {
    final row = (await db.rows(
      'SELECT body FROM operations WHERE project=? AND kind=? AND id=?',
      [project, kind, id],
    )).firstOrNull;
    return row == null ? null : jsonDecode(row['body']) as RowData;
  }

  Future<void> save(String kind, String id, Object value) => db.customStatement(
    'INSERT INTO operations VALUES(?,?,?,?) ON CONFLICT(project,kind,id) DO UPDATE SET body=excluded.body',
    [project, kind, id, jsonEncode(value)],
  );

  /// Both legacy extension gates apply before any decision can be recorded.
  Future<List<String>> unresolved(RowData doc, List<RowData> threads) async {
    final errors = <String>[];
    final spec = await get('constraints', doc['sha256']);
    if (spec != null && spec.isNotEmpty) {
      final binding = await sourceBinding(doc);
      final questions = _conflicts(spec);
      for (final question in questions) {
        final answer = await get(
          'answer',
          _orderHash([binding, spec, question]),
        );
        if (answer?['state'] != 'Resolved')
          errors.add('Obligation open · $question');
      }
    }
    for (final thread in threads) {
      if (thread['task'] == doc['taskId'] &&
          thread['required'] &&
          !thread['done']) {
        errors.add("Obligatory results · ${_shortId(thread)}");
      }
    }
    return errors;
  }

  Future<List<RowData>> quality(
    String repo,
    String? head,
    String? pinned,
  ) async {
    final result = <RowData>[];
    final tests = await series();
    for (final pair in await all('pr')) {
      final base = pair['base'] as RowData, tip = pair['head'] as RowData;
      if (pinned != null && tip['commit'] != pinned) continue;
      final number = pair['number'];
      final remote = await get('prRemote', '$number');
      final valid =
          remote == null ||
          ['head', 'base'].every((k) => remote[k] == pair[k]['commit']);
      final lines = [
        'Rules · No new findings, no declining coverage, unstable tests check.',
        "Basis ${base['commit']} · ${base['run']}",
        "Head ${tip['commit']} · ${tip['run']}",
      ];
      if (!valid || head != tip['commit']) {
        lines.add('Open · Head changed or unknown');
      } else if (base['environment'] != tip['environment']) {
        lines.add('Open · Environments not comparable');
      } else {
        if (base['findings'] == null || tip['findings'] == null) {
          lines.add('Open · Lack of findings');
        } else {
          final a = (base['findings'] as List).cast<String>().toSet(),
              b = (tip['findings'] as List).cast<String>().toSet();
          for (final (label, values) in [
            ('New', b.difference(a)),
            ('Fixed', a.difference(b)),
            ('Unchanged', a.intersection(b)),
          ]) {
            lines.add(
              "$label · ${values.isEmpty ? '–' : (values.toList()..sort()).join(', ')}",
            );
          }
        }
        if (base['coverage'] == null || tip['coverage'] == null) {
          lines.add('Open · Coverage missing');
        } else {
          final delta = tip['coverage'] - base['coverage'] as num;
          lines.add(
            "Coverage · ${delta.isNegative ? '' : '+'}${delta.toStringAsFixed(2)} percentage points",
          );
        }
        for (final test in tests.values) {
          if (test['commit'] == head && test['unstable'])
            lines.add('Unstable · ${test["test"]}');
        }
      }
      lines.add(
        remote == null
            ? 'Only local comparison'
            : valid
            ? 'Last GitHub Matches'
            : 'GitHub stand deviated or unconfirmed',
      );
      final url = 'https://github.com/$repo/pull/$number';
      for (final side in ['base', 'head']) {
        lines.add(
          "[$side · ${pair[side]['run']}](https://github.com/$repo/commit/${pair[side]['commit']})",
        );
      }
      result.add({
        'title': 'PR #$number',
        'lines': lines,
        'actions': [],
        'url': url,
        'format': 'md',
        'export': '# $url\n\n${lines.join("\n\n")}\n',
        'head': tip['commit'],
      });
    }
    return result;
  }
}

String _shortId(RowData thread) =>
    String.fromCharCodes((thread['id'] as String).runes.take(10));

void _validateDecision(RowData data) {
  _require(
    ['spec', 'review'].contains(data['stage']) &&
        ['approve', 'revise', 'stop'].contains(data['verdict']),
  );
  _text(data['reason'], 500, true);
  _text(
    data['evidence'],
    1000,
    data['stage'] == 'review' && data['verdict'] == 'approve',
  );
}

extension ApprovalQueue on Dashboard {
  Future<String?> _author(int task, int version) async {
    final row = (await db.rows(
      "SELECT id,actor FROM audit WHERE action='task.order' AND target=? ORDER BY id LIMIT 1",
      ['$task/v$version'],
    )).firstOrNull;
    if (row == null) return null;
    String? name = row['actor'];
    for (final change in await db.rows(
      "SELECT actor,target FROM audit WHERE action='rename-admin' AND id>? ORDER BY id",
      [row['id']],
    )) {
      if (change['actor'] == name) name = change['target'];
    }
    return name;
  }

  Future<RowData> _entry(
    RowData user,
    RowData task,
    String? head,
    _Records records,
  ) async {
    final id = task['id'] as int;
    final doc = (await versionAt(id))!;
    if (doc['project'] != records.project ||
        doc['repository'] != board.projects[records.project]!['repository'])
      throw const Denied();
    final version = doc['version'] as int;
    final owner = await _author(id, version);
    final history = await db.rows(
      "SELECT * FROM order_decisions WHERE task=? ORDER BY version DESC,stage='spec'",
      [id],
    );
    final current = history
        .where(
          (d) =>
              d['version'] == version &&
              d['sha'] == doc['sha256'] &&
              d['head'] == doc['commit'],
        )
        .toList();
    final last = current.firstOrNull;
    final stage =
        last != null &&
            (last['stage'] == 'review' || last['verdict'] == 'approve')
        ? 'review'
        : 'spec';
    var status = last != null && last['stage'] == stage
        ? last['verdict']
        : 'pending';
    final threads = (await records.all('thread'))
        .where((t) => t['order'] == doc['sha256'] && t['head'] == doc['commit'])
        .toList();
    final blocked = await records.unresolved(doc, threads);
    if (head == null) {
      blocked.add('Check checkout or git target.');
    } else if (head != doc['commit']) {
      blocked.add('Commit modified. Export new version.');
    }
    if (task['revision'] != doc['taskRevision'] || task['archived'])
      blocked.add('Card modified or archived. Check the version.');
    if (task['blockers'].isNotEmpty) blocked.add('Complete open predecessors.');
    if (owner == null || owner.isEmpty) blocked.add('Author not detectable.');
    if (blocked.isNotEmpty) status = 'stale';
    final pending = [
      if (status == 'pending') ...[
        if (stage == 'spec') 'Independent verification of the specification',
        "Testing for this commit · ${doc['tests']}",
      ],
      for (final thread in threads)
        if (!thread['required'] && !thread['done'])
          'Note · ${_shortId(thread)}',
    ];
    return {
      'document': doc,
      'threadIds': [for (final t in threads) t['id']],
      'author': owner,
      'stage': stage,
      'status': status,
      'blocked': blocked,
      'pending': pending,
      'history': history,
      'canDecide':
          status == 'pending' &&
          ['admin', 'operator'].contains(user['role']) &&
          owner != user['name'],
      'token': _orderHash([
        doc['sha256'],
        stage,
        current,
        owner,
        task['revision'],
        head,
        if (threads.isNotEmpty) threads,
      ]),
      'changes': _changes(await versionAt(id, version - 1), doc),
    };
  }

  Future<RowData> approvals(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final deciding = data['action'] == 'decide';
    final user = await identity();
    if (deciding) {
      _require(
        _keys(data, {
              'action',
              'project',
              'task',
              'stage',
              'token',
              'verdict',
              'reason',
              'evidence',
            }) &&
            data['task'] is int &&
            data['project'] is String,
      );
      if (!['admin', 'operator'].contains(user['role'])) throw const Denied();
      _validateDecision(data);
    } else {
      _require(_keys(data, {'action'}) && data['action'] == 'approvals');
    }
    bool scoped(RowData actor, String key) =>
        actor['role'] == 'admin' || actor['projects'].contains(key);
    const query =
        'SELECT DISTINCT t.id,t.project FROM tasks t JOIN work_orders w ON t.id=w.task ORDER BY t.id DESC';
    final keys = <String>{
      for (final row in await db.rows(query))
        if (board.projects.containsKey(row['project']) &&
            scoped(user, row['project']) &&
            (!deciding || row['project'] == data['project']))
          row['project'],
    };
    final heads = {for (final key in keys) key: await checkoutHead(key)};
    return db.write(() async {
      final actor = await identity();
      if (actor['sid'] != user['sid']) throw const Denied();
      final tasks = await board.graph();
      final result = <RowData>[];
      for (final row in await db.rows(query)) {
        final key = row['project'] as String, id = row['id'] as int;
        if (!heads.containsKey(key) ||
            !scoped(actor, key) ||
            deciding && id != data['task'])
          continue;
        final records = _Records(db, key);
        final item = await _entry(actor, tasks[id]!, heads[key], records);
        final doc = item['document'] as RowData;
        if (!deciding) {
          item['quality'] = await records.quality(
            doc['repository'],
            heads[key],
            doc['commit'],
          );
          result.add(item);
          continue;
        }
        if (item['token'] != data['token'] ||
            item['stage'] != data['stage'] ||
            item['status'] != 'pending')
          throw _stale;
        if (!item['canDecide']) throw const Denied();
        final stage = item['stage'], verdict = data['verdict'];
        await db.customStatement(
          'INSERT INTO order_decisions(task,version,stage,sha,head,actor,verdict,reason,evidence) VALUES(?,?,?,?,?,?,?,?,?)',
          [
            id,
            doc['version'],
            stage,
            doc['sha256'],
            doc['commit'],
            actor['name'],
            verdict,
            data['reason'].trim(),
            data['evidence'].trim(),
          ],
        );
        if (item['threadIds'].isNotEmpty) {
          await records.save('threadDecision', item['token'], {
            'stage': stage,
            'head': doc['commit'],
            'order': doc['sha256'],
            'verdict': verdict,
            'threads': item['threadIds'],
          });
        }
        await db.audit(
          actor['name'],
          'order.$stage.$verdict',
          "$key/$id/v${doc['version']}@${doc['commit']}#${doc['sha256']}",
        );
        return {'saved': true};
      }
      if (deciding) throw const Denied();
      return {'items': result};
    });
  }
}
