part of '../../factory_server.dart';

String? assignedOwner(RowData row, Map<String, String> people, int now) {
  final String owner = row['owner'];
  if (!people.containsKey(owner)) return null;
  final String? backup = row['backup'];
  if (row['until'] > now && backup != null && backup.isNotEmpty)
    return people.containsKey(backup) ? backup : null;
  return owner;
}

List<String> reviewCandidates(
  List<String> paths,
  List<RowData> rows,
  Map<String, String> people,
  String owner,
  Map<String, int> load,
  int stamp,
) {
  final choices = <String>{};
  for (final path in paths) {
    final best = rows
        .where((r) => path.startsWith(r['area']))
        .sortedBy<num>((r) => -(r['area'] as String).runes.length)
        .firstOrNull;
    if (best == null) return [];
    final user = assignedOwner(best, people, stamp);
    if (user == null ||
        user == owner ||
        !['admin', 'operator'].contains(people[user]))
      return [];
    choices.add(user);
  }
  return choices.sorted((a, b) {
    final delta = (load[a] ?? 0) - (load[b] ?? 0);
    return delta == 0 ? a.compareTo(b) : delta;
  });
}

const waiverRules = {
  'Integrity': false,
  'Hardware': false,
  'Rights': false,
  'Documentation': true,
  'Recommendation': true,
};
bool validWaiver(
  RowData item,
  String order,
  Map<String, String> people,
  int now,
) =>
    waiverRules[item['rule']] == true &&
    item['policy'] == _orderHash(waiverRules) &&
    item['order'] == order &&
    item['expires'] > now &&
    item['owner'] != item['reviewer'] &&
    people.containsKey(item['owner']) &&
    ['admin', 'operator'].contains(people[item['reviewer']]);

String waiverExpiry(RowData row, int stamp) => row['expires'] <= stamp
    ? 'Expired'
    : 'Check current permissions in the dashboard';

String _dueAt(int stamp) {
  if (stamp == 0) return 'open';
  final value = DateTime.fromMillisecondsSinceEpoch(stamp * 1000, isUtc: true);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(value.day)}.${two(value.month)}.${value.year} ${two(value.hour)}:${two(value.minute)} UTC';
}

extension _ReviewGovernance on _OperationsPage {
  Future<Map<String, String>> members() async => {
    for (final row in await db.rows(
      'SELECT name,role,projects FROM accounts WHERE enabled=1',
    ))
      if (row['role'] == 'admin' ||
          jsonDecode(row['projects']).contains(project))
        row['name']: row['role'],
  };

  Future<List<RowData>> responsibility() async {
    final users = await members();
    final cards = <RowData>[];
    if (admin)
      cards.add(
        _card(
          'Project responsibility',
          [],
          actions: [
            _choice('Assignments', 'set', '', {
              'Area': 'lib/',
              'Account': users.keys.sorted(),
              'Delegate': ['–', ...users.keys.sorted()],
              'Workflow': 'Unix seconds or 0',
            }),
          ],
        ),
      );
    if (op == 'set') {
      requireRole(adminOnly: true);
      final owner = fields['Account'],
          backup = fields['Delegate'],
          until = int.parse(fields['Workflow']);
      final String path = fields['Area'].trim();
      _allowed(
        users.containsKey(owner) &&
            path.isNotEmpty &&
            path.runes.length < 160 &&
            !path.contains('..') &&
            !path.startsWith('/'),
      );
      _allowed(
        backup == '–' ||
            users.containsKey(backup) &&
                backup != owner &&
                now < until &&
                until <= now + 86400 * 365,
      );
      await save('ownership', path, {
        'area': path,
        'owner': owner,
        'backup': backup == '–' ? null : backup,
        'until': until,
      });
    }
    final rows = await all('ownership');
    if (rows.isEmpty) cards.add(_card('No jurisdiction', []));
    for (final row in rows) {
      final person = assignedOwner(row, users, now),
          old = await get('contact', row['area']);
      if ((old == null ? '' : old['person']) != person) {
        await save('contact', row['area'], {'person': person});
        await db.audit(
          actor['name'],
          'ownership.changed',
          "$project/${row['area']}",
        );
      }
      cards.add(
        _card(row['area'], [
          person ?? 'Jurisdiction unclear · Checking account or access',
          if (person == actor['name']) 'Own jurisdiction',
          if (row['backup'] != null) "Representation until ${row['until']}",
        ]),
      );
    }
    return cards;
  }

  Future<List<RowData>> assignReviews() async {
    final head = app.links().containsKey(project)
        ? await app.checkoutHead(project)
        : null;
    final users = await members(), load = <String, int>{};
    for (final row in await all('assignment')) {
      if (reports.populated(await stored('closed', row['ref']))) continue;
      for (final name in row['people']) {
        load[name] = (load[name] ?? 0) + 1;
      }
    }
    final cards = <RowData>[];
    final responsibilities = await all('ownership');
    for (final doc in await latestOrders()) {
      final String order = doc['sha256'];
      if (head != doc['commit']) {
        cards.add(_card("#${doc['taskId']} · Head modified", []));
        continue;
      }
      final owner = await app._author(doc['taskId'], doc['version']);
      if (op == 'paths' && ref == order) {
        final paths = jsonDecode(fields['Paths JSON']) as List;
        _allowed(
          paths.every(
            (path) =>
                path is String && !path.contains('..') && !path.startsWith('/'),
          ),
        );
        await save('paths', order, paths);
      }
      final paths = ((await stored('paths', order) ?? []) as List)
          .cast<String>();
      final choices = owner == null
          ? <String>[]
          : reviewCandidates(paths, responsibilities, users, owner, load, now);
      final token = _orderHash([order, paths, choices]);
      if (op == 'assign' && ref == token) {
        _allowed(choices.isNotEmpty);
        await save('assignment', order, {
          'ref': order,
          'head': head,
          'people': choices,
          'paths': paths,
          'due': now + 172800,
        });
      }
      final saved = await get('assignment', order);
      cards.add(
        _card(
          "#${doc['taskId']} · v${doc['version']}",
          [
            head,
            ...paths,
            choices.isEmpty
                ? 'Locked · Independent jurisdiction is missing'
                : "Proposal for a proposal · ${choices.map((name) => '$name (${load[name] ?? 0} open)').join(', ')}",
            if (saved != null &&
                const ListEquality().equals(saved['paths'], paths) &&
                const SetEquality().equals(
                  (saved['people'] as List).toSet(),
                  choices.toSet(),
                ))
              'Associated',
          ],
          actions: [
            if (operator)
              _choice('Proposal for a proposal', 'paths', order, {
                'Paths JSON': '["lib/main.dart"]',
              }),
            if (operator && choices.isNotEmpty)
              _choice('Locally assigned', 'assign', token),
          ],
        ),
      );
    }
    return cards;
  }

  Future<List<RowData>> reviewThreads() async {
    final tree = await linkedTree(), head = tree?.head;
    final docs = {
      for (final d in await latestOrders())
        if (d['commit'] == head) "${d['taskId']}": d,
    };
    final cards = <RowData>[];
    if (tree != null && docs.isNotEmpty && operator) {
      cards.add(
        _card(
          'New note',
          [head],
          actions: [
            _choice('Opening the Thread', 'new', '', {
              'Order': docs.keys.toList(),
              'Baseline': 'SHA',
              'Path': 'lib/main.dart',
              'Page': ['base', 'head'],
              'From': '1',
              'Until': '3',
              'Type': ['Required', 'Note'],
              'Text': 'Finding',
            }),
          ],
        ),
      );
    }
    if (op == 'new') {
      final doc = docs[fields['Order']];
      _allowed(tree != null && doc != null);
      final String base = fields['Baseline'],
          path = fields['Path'],
          side = fields['Page'],
          text = fields['Text'];
      final start = int.parse(fields['From']), end = int.parse(fields['Until']);
      _sha(base);
      _sha(head);
      _allowed(
        ['base', 'head'].contains(side) &&
            start > 0 &&
            start <= end &&
            end < start + 80,
      );
      _allowed(
        RegExp(r'^[a-zA-Z0-9_./-]+$').hasMatch(path) && !path.contains('..'),
      );
      final source = side == 'head'
          ? tree!
          : await _ReportTree.read(tree!.root, base);
      final rows = const LineSplitter().convert(await source.blob(path));
      _allowed(
        end <= rows.length &&
            ['Required', 'Note'].contains(fields['Type']) &&
            text.trim().isNotEmpty &&
            text.runes.length <= 2000,
      );
      final id = _identifier();
      await save('thread', id, {
        'id': id,
        'repository': doc!['repository'],
        'task': doc['taskId'],
        'head': head,
        'base': base,
        'order': doc['sha256'],
        'path': path,
        'side': side,
        'start': fields['From'],
        'end': fields['Until'],
        'required': fields['Type'] == 'Required',
        'digest': _orderHash(rows.sublist(start - 1, end)),
        'done': false,
        'events': [
          [actor['name'], now, text],
        ],
      });
    }
    for (final decision in await all('threadDecision')) {
      cards.add(
        _card("Decision · ${decision['stage']}", [
          decision['head'],
          decision['verdict'],
          ...decision['threads'],
        ]),
      );
    }
    for (final row in await all('thread')) {
      final String id = row['id'];
      final stale =
          head != row['head'] ||
          !docs.values.any((d) => d['sha256'] == row['order']);
      if (op == 'reply' && ref == id) {
        final String text = fields['Text'], action = fields['Action'];
        _allowed(
          !stale &&
              fields['token'] == _orderHash(row) &&
              text.trim().isNotEmpty &&
              text.trim().runes.length <= 2000,
          'Thread changed or outdated.',
        );
        _allowed(['Answer', 'Resolve', 'Reopen'].contains(action));
        if (action != 'Answer') row['done'] = action == 'Resolve';
        row['events'].add([actor['name'], now, '$action · $text']);
        await save('thread', id, row);
      }
      cards.add(
        _card(
          "${row['required'] ? 'Required' : 'Note'} · ${id.substring(0, min(id.length, 10))}",
          [
            stale
                ? 'Stale'
                : row['done']
                ? 'Done'
                : 'Open',
            row['repository'] ?? app.board.projects[project]!['repository'],
            "${row['base']} → ${row['head']}",
            "${row['path']} · ${row['side']} · ${row['start']}–${row['end']}",
            for (final e in row['events']) "${e[0]} · ${e[1]} · ${e[2]}",
          ],
          actions: [
            if (!stale && operator)
              _choice(
                'Save',
                'reply',
                id,
                {
                  'Action': ['Answer', 'Resolve', 'Reopen'],
                  'Text': 'Answer',
                },
                {'token': _orderHash(row)},
              ),
          ],
        ),
      );
    }
    return cards;
  }

  Future<List<RowData>> derogations() async {
    final users = await members(), cards = <RowData>[];
    for (final doc in await latestOrders()) {
      final String order = doc['sha256'];
      final author = await app._author(doc['taskId'], doc['version']);
      if (op == 'request' && ref == order) {
        final String rule = fields['Rule'], reason = fields['Reason'];
        final expires = int.parse(fields['Until']);
        _allowed(
          waiverRules[rule] == true &&
              reason.trim().isNotEmpty &&
              expires > now &&
              expires <= now + 2592000,
        );
        final data = {
          'rule': rule,
          'owner': actor['name'],
          'policy': _orderHash(waiverRules),
          'order': order,
          'expires': expires,
          'reason': String.fromCharCodes(reason.runes.take(500)),
          'commit': doc['commit'],
        };
        await save('waiver', _orderHash(data), data);
      }
      cards.add(
        _card(
          "#${doc['taskId']} · v${doc['version']}",
          [
            _orderHash(waiverRules),
            for (final e in waiverRules.entries)
              "${e.key} · ${e.value ? 'Temporary derogation possible' : 'zwingend'}",
          ],
          actions: [
            if (operator)
              _choice('Request for derogation', 'request', order, {
                'Rule': [
                  for (final e in waiverRules.entries)
                    if (e.value) e.key,
                ],
                'Reason': 'Reason',
                'Until': 'Unix seconds',
              }),
          ],
        ),
      );
      for (final row in await all('waiver')) {
        if (row['order'] != order) continue;
        final token = _orderHash(row);
        final independent =
            operator &&
            actor['name'] != author &&
            actor['name'] != row['owner'];
        if (op == 'confirm' && ref == token) {
          _allowed(independent && row['reviewer'] == null);
          row['reviewer'] = actor['name'];
          _allowed(validWaiver(row, order, users, now));
          await save('waiver', token, row);
        }
        cards.add(
          _report(
            row['rule'],
            row,
            [
              row['reason'],
              validWaiver(row, order, users, now)
                  ? 'Effective'
                  : 'Open or expired',
              'Exception does not change the measured value',
            ],
            actions: [
              if (independent && row['reviewer'] == null)
                _choice('Independent confirmation', 'confirm', _orderHash(row)),
            ],
          ),
        );
      }
    }
    return cards;
  }

  Future<List<RowData>> personalInbox() async {
    final String name = actor['name'];
    final users = await members(), entries = <String, (RowData, String, int)>{};
    final waivers = await all('waiver');
    for (final doc in await latestOrders()) {
      final String order = doc['sha256'];
      String key(String source) => _orderHash([name, order, source]);
      final assignment = await get('assignment', order);
      if (assignment != null &&
          assignment['people'].contains(name) &&
          operator) {
        entries[key(_orderHash(assignment))] = (
          doc,
          'Review assignment',
          assignment['due'] as int,
        );
      }
      for (final question in await unresolved(doc, [])) {
        entries[key(question)] = (doc, question, 0);
      }
      for (final waiver in waivers) {
        if (validWaiver(waiver, order, users, now) &&
            [waiver['reviewer'], waiver['owner']].contains(name) &&
            waiver['expires'] <= now + 172800) {
          entries[key(_orderHash(waiver))] = (
            doc,
            "Derogation · ${waiver['rule']}",
            waiver['expires'] as int,
          );
        }
      }
    }
    const labels = {
      'read': 'Read',
      'defer': 'Morgen',
      'done': 'Done',
      'open': 'Open again',
    };
    if (op.isNotEmpty) {
      _allowed(entries.containsKey(ref) && labels.containsKey(op));
      await save('inbox', ref, {
        'state': op,
        'until': op == 'defer' ? now + 86400 : 0,
      });
    }
    var unread = 0;
    final cards = <RowData>[];
    for (final entry in entries.entries) {
      final (doc, source, due) = entry.value;
      final data = await get('inbox', entry.key);
      var state = data?['state'] ?? 'open';
      if (state == 'defer' && data!['until'] <= now) state = 'open';
      if (state == 'open') unread++;
      cards.add(
        _card(
          "#${doc['taskId']} · v${doc['version']}",
          [source, state, 'Due · ${_dueAt(due)}', doc['commit']],
          extra: {
            'url':
                "https://github.com/${doc['repository']}/issues/${doc['issue']}",
          },
          actions: [
            if (operator)
              for (final action in labels.entries)
                _choice(action.value, action.key, entry.key),
          ],
        ),
      );
    }
    return [
      _card('$unread unread · ${cards.length} Processes', [name]),
      ...cards,
    ];
  }
}
