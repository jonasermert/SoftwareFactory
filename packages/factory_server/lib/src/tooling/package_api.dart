part of '../../factory_server.dart';

Future<RowData> inspectDartApi(
  Directory root,
  String entry,
  String from,
  String to, {
  bool offline = false,
}) async {
  final notes = <String>[];
  Future<Map<String, RowData>> inventory(String ref) async {
    _sha(ref);
    final tree = await _ReportTree.read(root, ref);
    _allowed(
      entry.startsWith('lib/') &&
          !entry.startsWith('lib/src/') &&
          tree.files.containsKey(entry),
    );
    final files = <String, String>{
      for (final name in tree.files.keys)
        if (name.startsWith('lib/') && name.endsWith('.dart'))
          name: await tree.blob(name),
    };
    return api.dartSymbols(files, entry, notes);
  }

  final before = await inventory(from), after = await inventory(to);
  final changes = api.compareSymbols(before, after);
  return {
    'schema': 2,
    'base': from,
    'head': to,
    if (!offline) 'entry': entry,
    'before': before,
    'after': after,
    'notes': notes,
    'changes': changes,
    if (offline)
      'version': changes.any((v) => v['base'] != null)
          ? 'Checking Major'
          : changes.isEmpty
          ? 'Test manually'
          : 'Checking minor',
  };
}

RowData packageSubset(RowData data, List<String> args) {
  final keys = (ArgParser()..addMultiOption('project', splitCommas: false))
      .parse(args);
  final allowed = keys.multiOption('project').toSet();
  _allowed(allowed.isNotEmpty && keys.rest.isEmpty);
  final projects = <String, dynamic>{
    for (final entry in (data['projects'] as RowData).entries)
      if (allowed.contains(entry.key)) entry.key: entry.value,
  };
  return {'projects': projects, 'edges': api.packageLinks(projects)};
}

extension _PackageApi on _OperationsPage {
  String _packageMember(String key) {
    final path = (app.board.projects[key]!['directory'] as String? ?? '.')
        .replaceAll(RegExp(r'^[./]+|[./]+$'), '');
    return path.isEmpty ? '.' : path;
  }

  Future<Map<String, RowData>> packageCatalog() async {
    final result = <String, RowData>{};
    for (final link in app.links().entries) {
      final key = link.key;
      if (!_visible(key) || app.board.projects[key]!['available'] == false)
        continue;
      final head = await app.checkoutHead(key);
      if (head == null || app.links()[key] != link.value) continue;
      try {
        final tree = await _ReportTree.read(Directory(link.value), head);
        final dir = _packageMember(key);
        final prefix = dir == '.' ? '' : '$dir/';
        final spec = await tree.manifest('${prefix}pubspec.yaml');
        final path = '${prefix}pubspec.lock';
        final lock = tree.files.containsKey(path)
            ? await tree.manifest(path)
            : <String, dynamic>{};
        if (spec['name'] is! String ||
            app.links()[key] != link.value ||
            await app.checkoutHead(key) != head)
          continue;
        result[key] = {
          'name': spec['name'],
          'commit': head,
          'locked': lock.isNotEmpty,
          'edges': api.packageDependencies(spec, lock),
        };
      } catch (_) {
        // A missing, invalid or redirected manifest cannot identify a provider.
        continue;
      }
    }
    return result;
  }

  Future<List<RowData>> packageRelations() async {
    _allowed(op.isEmpty);
    final projects = await packageCatalog();
    final edges = api.packageLinks(projects);
    final cards = [
      _report(
        'Package overview',
        {'projects': projects, 'edges': edges},
        [
          for (final edge in edges)
            if (edge['provider'] != null)
              "${edge['consumer']} → ${edge['provider']}",
        ],
      ),
    ];
    for (final project in projects.entries) {
      final key = project.key, row = project.value;
      final consumers = edges
          .where((e) => e['provider'] == key)
          .map((e) => e['consumer']);
      cards.add(
        _card(key, [
          row['commit'],
          row['locked'] ? 'Lock file available' : 'Lock file missing',
          "Used by · ${consumers.join(', ')}",
          for (final e in edges.where((e) => e['consumer'] == key))
            "${e['package']} · ${e['source']} · ${e['direct'] ? 'direct' : 'transitive'}${e['override'] ? ' · Override' : ''}${e['conflict']
                ? ' · Conflict of names'
                : e['provider'] == null
                ? ' · External or unexplained'
                : ''}",
        ]),
      );
    }
    return cards;
  }

  Future<List<RowData>> apiComparison() async {
    final root = app.links()[project], head = await app.checkoutHead(project);
    if (root == null || head == null || app.links()[project] != root)
      return [_card('Checkout missing', [])];
    final cards = [
      _card(
        'API statement · v2',
        ['Source text analysis. Manually check complex exports and overloads.'],
        actions: [
          if (operator)
            _choice('Compare API', 'compare', '', {
              'Baseline': 'Commit',
              'Library': 'lib/package.dart',
            }),
        ],
      ),
    ];
    if (op == 'compare') {
      final data = await inspectDartApi(
        Directory(root),
        fields['Library'],
        fields['Baseline'],
        head,
      );
      _allowed(
        app.links()[project] == root && await app.checkoutHead(project) == head,
      );
      await save('api', head, data);
    }
    final data = await get('api', head);
    if (data != null) {
      cards.add(
        _report('Check version selection manually', data, [...?data['notes']]),
      );
      final repo = app.board.projects[project]!['repository'];
      for (final row in data['changes']) {
        for (final side in ['base', 'head']) {
          final v = row[side];
          if (v == null || !RegExp(r'^[\w./-]+$').hasMatch(v['path'])) continue;
          cards.add(
            _card(
              "${row['status']} · $side",
              [v['signature']],
              extra: {
                'url':
                    "https://github.com/$repo/blob/${data[side]}/${v['path']}#L${v['line']}-L${v['line']}",
              },
            ),
          );
        }
      }
    }
    return cards;
  }
}
