part of '../../factory_server.dart';

extension _SourceText on _ReportTree {
  Future<(RowData, String)> extractSource(RowData item) async {
    final String name = item['path'];
    final start = int.parse(item['start'].toString()),
        end = int.parse(item['end'].toString());
    _allowed(
      RegExp(r'^(?:README\.md|docs/[a-zA-Z0-9_./-]+\.(?:md|txt))$')
              .hasMatch(name) &&
          !name.contains('..'),
    );
    _allowed(start >= 1 && start <= end && end < start + 80);
    final lines = const LineSplitter().convert(await blob(name));
    _allowed(end <= lines.length);
    final text = lines.sublist(start - 1, end).join('\n'),
        size = utf8.encode(text).length;
    _allowed(size <= 8192 && text.trim().isNotEmpty);
    return (
      <String, dynamic>{
        'path': name,
        'start': start,
        'end': end,
        'size': size,
        'sha256': _digest(text),
      },
      text,
    );
  }

  Future<bool> verifySources(RowData data) async {
    _allowed(data['schema'] == 'factory.sources.v1' && data['commit'] == head);
    final sources = data['sources'] as List;
    _allowed(sources.isNotEmpty && sources.length <= 10);
    for (final item in sources) {
      if (!const DeepCollectionEquality().equals(
        item,
        (await extractSource(item)).$1,
      ))
        return false;
    }
    return true;
  }
}

Future<bool> verifySourceFile(
  Directory factory,
  Directory checkout,
  RowData data,
) async {
  final catalog = parseProjectRegistry(
    File(p.join(factory.path, 'config', 'projects.yaml')).readAsStringSync(),
  );
  final profile = catalog[data['project']];
  _allowed(profile != null && profile['available'] != false);
  await verifyGitOrigin(checkout, profile!['repository'] as String);
  final head = await _inspectGit(checkout, [
    'rev-parse',
    '--verify',
    'HEAD^{commit}',
  ]);
  return (await _ReportTree.read(checkout, head)).verifySources(data);
}

RowData selectWorkerContext(List sources, RowData rules) {
  _allowed(_keys(rules, {'required', 'types', 'limit'}));
  final types = (rules['types'] as List).cast<String>();
  int remaining = rules['limit'];
  _allowed(
    remaining > 0 &&
        remaining <= 65536 &&
        types.isNotEmpty &&
        types.every({'md', 'txt'}.contains),
  );
  final mandatory = (rules['required'] as List).cast<String>().toSet();
  final missing = mandatory.difference(
    sources.map((v) => v['path'] as String).toSet(),
  );
  final unique = {
    for (final row in sources) (row['path'], row['start'], row['end']): row,
  };
  final keys = unique.keys.sorted((a, b) {
    final first = mandatory.contains(a.$1), second = mandatory.contains(b.$1);
    if (first != second) return first ? -1 : 1;
    final path = a.$1.compareTo(b.$1) as int;
    if (path != 0) return path;
    return a.$2 == b.$2 ? a.$3.compareTo(b.$3) : a.$2.compareTo(b.$2);
  });
  final items = <RowData>[];
  for (final key in keys) {
    final row = unique[key] as RowData;
    final String name = row['path'];
    final need = mandatory.contains(name);
    final reason = !types.contains(name.split('.').last)
        ? 'Typ locked'
        : row['size'] > remaining
        ? 'Too big'
        : need
        ? 'Required'
        : 'Optional';
    final take = reason == 'Required' || reason == 'Optional';
    if (take) {
      remaining -= row['size'] as int;
    } else if (need) {
      missing.add(name);
    }
    items.add({...row, 'selected': take, 'reason': reason});
  }
  return {'blocked': missing.sorted(), 'remaining': remaining, 'items': items};
}

List<String> _conflicts(RowData spec) {
  _allowed(_keys(spec, {'include', 'exclude', 'tests', 'platforms'}));
  for (final key in ['include', 'exclude', 'platforms']) {
    _allowed(spec[key] is List && spec[key].every((v) => v is String));
  }
  final collisions = (spec['include'] as List)
      .cast<String>()
      .toSet()
      .intersection((spec['exclude'] as List).cast<String>().toSet());
  final tests = spec['tests'] as RowData;
  return [
    for (final path in collisions.sorted()) 'Scope and exclusion · $path',
    for (final key in tests.keys.sorted())
      if (!reports.populated(tests[key]) ||
          !spec['platforms'].contains(tests[key]))
        "Test $key · Platform ${reports.populated(tests[key]) ? tests[key] : 'missing'} Not agreed",
  ];
}

const _steps = ['Specifications', 'Implementation', 'QA', 'Review'];
int validateHandoff(RowData data) {
  _allowed(
    data['schema'] == 'factory.handoff.v1' &&
        data['questions'] is List &&
        data['questions'].isEmpty,
  );
  int index = 0;
  for (final event in data['events'] as List) {
    _allowed(index < _steps.length && event['step'] == _steps[index]);
    _allowed(
      [
        'commit',
        'source',
        'order',
      ].every((k) => event[k] != null && event[k] == data[k]),
    );
    _allowed(
      ['Accept', 'Return'].contains(event['result']) &&
          event['reason'].trim().isNotEmpty &&
          event['proof'].trim().isNotEmpty,
    );
    _allowed(
      event['actor'] != null &&
          event['sender'] != null &&
          event['actor'] != event['sender'] &&
          event['actor'] != data['author'],
    );
    index = event['result'] == 'Accept' ? index + 1 : max(0, index - 1);
  }
  return index;
}

List<RowData> routingDiff(RowData a, RowData b) {
  _allowed(_keys(b, a.keys.toSet()));
  final result = <RowData>[];
  for (final sample in a.keys) {
    final before = a[sample] as RowData, after = b[sample] as RowData;
    _allowed(_keys(after, before.keys.toSet()));
    for (final key in before.keys) {
      final x = before[key] as List, y = after[key] as List;
      _allowed(y.every((v) => v is String));
      if (!const ListEquality().equals(x, y)) {
        result.add({
          'case': sample,
          'field': key,
          'before': x,
          'after': y,
          'lostReview':
              key == 'roles' &&
              x.contains('reviewer') &&
              !y.contains('reviewer'),
        });
      }
    }
  }
  return result;
}

const _defaultRouting = <String, dynamic>{
  'Markdown': {
    'roles': ['writer', 'reviewer'],
    'checks': ['links'],
    'questions': [],
    'context': ['md'],
  },
  'Flutter': {
    'roles': ['flutter-builder', 'qa', 'reviewer'],
    'checks': ['analyze', 'flutter test'],
    'questions': [],
    'context': ['md', 'dart'],
  },
  'Dart': {
    'roles': ['dart-builder', 'qa', 'reviewer'],
    'checks': ['analyze', 'dart test'],
    'questions': [],
    'context': ['md', 'dart'],
  },
  'Multi-project': {
    'roles': ['foreman'],
    'checks': ['campaign'],
    'questions': ['Separate objectives'],
    'context': ['md'],
  },
  'Rejected': {
    'roles': [],
    'checks': [],
    'questions': ['Access is missing'],
    'context': [],
  },
};

extension _WorkerHandoffs on _OperationsPage {
  Future<List<RowData>> sourceList() async {
    final shared = app.shared.contains(project);
    final tree = shared ? await linkedTree() : null;
    final docs = await latestOrders();
    final cards = <RowData>[];
    if (op.isNotEmpty) {
      _allowed(shared && tree != null && ['preview', 'bind'].contains(op));
      final doc = docs.firstWhereOrNull((v) => v['sha256'] == ref);
      _allowed(
        doc != null && tree!.head == doc['commit'],
        'Order or commit obsolete.',
      );
      final raw = jsonDecode(fields['Sources JSON']) as List;
      _allowed(raw.isNotEmpty && raw.length <= 10);
      final values = [for (final item in raw) await tree!.extractSource(item)];
      final data = {
        'schema': 'factory.sources.v1',
        'project': project,
        'commit': tree!.head,
        'order': ref,
        'task': doc!['taskId'],
        'version': doc['version'],
        'sources': [for (final pair in values) pair.$1],
      };
      if (op == 'bind') {
        _allowed(
          fields['preview'] == _orderHash(data) &&
              await app.checkoutHead(project) == tree.head,
        );
        await keepVersion('sources', data);
      } else {
        cards.add(
          _card(
            'Preview',
            [
              for (final (item, text) in values)
                "${item['path']} · ${item['start']}–${item['end']}\n$text",
            ],
            actions: [
              _choice('Binding of choices', 'bind', ref, {}, {
                ...fields,
                'preview': _orderHash(data),
              }),
            ],
          ),
        );
      }
    }
    if (!shared)
      cards.add(
        _card('Project knowledge not released', [
          'FACTORY_KNOWLEDGE check. Content remains hidden.',
        ]),
      );
    for (final d in docs) {
      cards.add(
        _card(
          "Order #${d['taskId']} · v${d['version']}",
          [d['commit']],
          actions: [
            if (tree?.head == d['commit'] && operator)
              _choice('Preview', 'preview', d['sha256'], {
                'Sources JSON': '[{"path":"README.md","start":1,"end":3}]',
              }),
          ],
        ),
      );
    }
    for (final data in await all('sources')) {
      final title =
          "#${data['task']} v${data['version']} · ${_orderHash(data).substring(0, 12)}";
      if (!shared) {
        cards.add(_card(title, ['Access to the EU']));
        continue;
      }
      var active = false;
      try {
        active =
            docs.any((d) => d['sha256'] == data['order']) &&
            tree != null &&
            await tree.verifySources(data);
      } on Denied {
        active = false;
      } on FormatException {
        active = false;
      }
      cards.add(
        _report(title, data, [
          active ? 'Current' : 'Stale',
          data['commit'],
          for (final v in data['sources'])
            "${v['path']} · ${v['start']}–${v['end']} · ${v['sha256']}",
        ]),
      );
    }
    return cards;
  }

  Future<List<RowData>> workerContext() async {
    if (!app.shared.contains(project))
      return [_card('No access to project knowledge', [])];
    final tree = await linkedTree();
    final docs = await latestOrders();
    final roles = app.board.agents.sorted(), cards = <RowData>[];
    for (final data in await all('sources')) {
      if (!docs.any((d) => d['sha256'] == data['order']) ||
          tree == null ||
          tree.head != data['commit'] ||
          !await tree.verifySources(data))
        continue;
      final key = _orderHash(data);
      if (op == 'set' && ref == key) {
        final String role = fields['Role'];
        _allowed(roles.contains(role));
        final policy = objectField('Rules JSON');
        selectWorkerContext(data['sources'], policy);
        await save('context', key + role, policy);
      }
      cards.add(
        _card(
          'Selection ${key.substring(0, 12)}',
          ['Size limit in UTF-8-Bytes. Compulsory paths first.'],
          actions: [
            if (operator)
              _choice('Save rules', 'set', key, {
                'Role': roles,
                'Rules JSON':
                    '{"required":["README.md"],"types":["md"],"limit":4096}',
              }),
          ],
        ),
      );
      for (final role in roles) {
        final policy = await get('context', key + role);
        if (policy == null) continue;
        final row = selectWorkerContext(data['sources'], policy)
          ..addAll({'role': role, 'source': key});
        cards.add(
          _report(
            "$role · ${row['blocked'].isEmpty ? 'Ready' : 'Locked'}",
            row,
            [
              "Rest · ${row['remaining']} Bytes",
              _orderHash(row),
              ...row['blocked'],
              for (final item in row['items'])
                "${item['path']} · ${item['size']} B · ${item['reason']}",
            ],
          ),
        );
      }
    }
    return cards;
  }

  Future<List<RowData>> mandatoryQuestions() async {
    final cards = <RowData>[];
    for (final d in await latestOrders()) {
      final String order = d['sha256'];
      if (op == 'check' && ref == order) {
        final spec = objectField('Specifications JSON');
        _conflicts(spec);
        await save('constraints', order, spec);
      }
      cards.add(
        _card(
          "Order #${d['taskId']} · v${d['version']}",
          [d['scope'], d['limits'], d['tests']],
          actions: [
            if (operator)
              _choice('Testing specifications', 'check', order, {
                'Specifications JSON': '{"include":["lib/a.dart"],"exclude":[],"platforms":["ios"],"tests":{"smoke":"ios"}}',
              }),
          ],
        ),
      );
      final spec = await get('constraints', order);
      if (spec == null || spec.isEmpty) continue;
      final binding = await sourceBinding(d);
      for (final q in _conflicts(spec)) {
        final key = _orderHash([binding, spec, q]);
        if (op == 'answer' && ref == key) {
          final status = fields['Status'],
              reason = fields['Answer'].trim() as String;
          _allowed(
            ['Answered', 'Deferred', 'Resolved'].contains(status) &&
                reason.isNotEmpty &&
                reason.runes.length <= 1000,
          );
          await save('answer', key, {
            'state': status,
            'reason': reason,
            'actor': actor['name'],
          });
        }
        final old = await get('answer', key);
        cards.add(
          _card(
            q,
            [
              'Specifications · ${_orderHash(spec)}',
              old?['state'] ?? 'Open',
              old?['reason'],
            ],
            actions: [
              if (operator)
                _choice('Save your answer', 'answer', key, {
                  'Status': ['Answered', 'Deferred', 'Resolved'],
                  'Answer': 'Reason',
                }),
            ],
          ),
        );
      }
    }
    return cards;
  }

  Future<List<RowData>> transferChain() async {
    final cards = <RowData>[];
    final sources = await all('sources');
    for (final d in await latestOrders()) {
      final binding = await sourceBinding(d),
          questions = await unresolved(d, []);
      final task = d['taskId'];
      if (questions.isNotEmpty ||
          !sources.any((s) => s['order'] == d['sha256'])) {
        cards.add(
          _card(
            '#$task · Transfer blocked',
            questions.isEmpty ? ['Source selection missing'] : questions,
          ),
        );
        continue;
      }
      final author = await app._author(task, d['version']);
      final List events = await stored('handoff', binding) ?? [];
      final data = {
        'schema': 'factory.handoff.v1',
        'source': binding,
        'commit': d['commit'],
        'order': d['sha256'],
        'author': author,
        'questions': questions,
        'events': events,
      };
      var index = validateHandoff(data);
      if (op == 'submit' && ref == binding) {
        _allowed(
          author != null &&
              author.isNotEmpty &&
              fields['token'] == _orderHash(data) &&
              index < _steps.length,
        );
        events.add({
          'step': _steps[index],
          'order': d['sha256'],
          'source': binding,
          'commit': d['commit'],
          'actor': actor['name'],
          'sender': events.isEmpty ? author : events.last['actor'],
          'reason': fields['Reason'],
          'proof': fields['Evidence'],
          'result': fields['Decision'],
        });
        index = validateHandoff(data);
        await save('handoff', binding, events);
      }
      final complete = index == _steps.length;
      cards.add(
        _report(
          "#$task · ${complete ? 'Complete' : _steps[index]}",
          data,
          [
            d['commit'],
            binding,
            for (final e in events)
              "${e['step']} · ${e['actor']} · ${e['result']} · ${e['reason']} · ${e['proof']}",
          ],
          actions: [
            if (!complete && operator && actor['name'] != author)
              _choice(
                'Keeping the hand over',
                'submit',
                binding,
                {
                  'Decision': ['Accept', 'Return'],
                  'Reason': 'Result',
                  'Evidence': 'Test report or artifact ID',
                },
                {'token': _orderHash(data)},
              ),
          ],
        ),
      );
    }
    return cards;
  }

  Future<List<RowData>> routingSamples() async {
    final base = await get('routing', 'expected') ?? _defaultRouting;
    final cards = [
      _report(
        'Reference cases',
        base,
        [...base.keys],
        actions: [
          if (operator)
            _choice('Comparisons', 'compare', '', {
              'Rules JSON': 'Amended reference export',
            }),
        ],
      ),
    ];
    if (op.isNotEmpty) {
      final candidate = objectField('Rules JSON');
      final changes = routingDiff(base, candidate),
          key = _orderHash([base, candidate]);
      if (op == 'accept') {
        requireRole(adminOnly: true);
        _allowed(ref == key && fields['Reason'].trim().isNotEmpty);
        await save('routingHistory', key, {
          'reason': fields['Reason'],
          'actor': actor['name'],
          'changes': changes,
        });
        await save('routing', 'expected', candidate);
        cards.add(_card('Reference updated', []));
      } else {
        _allowed(op == 'compare');
        cards.add(
          _report(
            'Deviations',
            changes,
            changes.map(_reportLine).toList(),
            actions: [
              if (changes.isNotEmpty && admin)
                _choice('Take over the reference', 'accept', key, {
                  'Reason': 'Reason for change',
                }, fields),
            ],
          ),
        );
      }
    }
    return cards;
  }
}
