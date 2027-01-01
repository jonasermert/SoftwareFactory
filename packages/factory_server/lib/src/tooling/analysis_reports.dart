part of '../../factory_server.dart';

String _reportLine(dynamic value) {
  if (value is Map)
    return '{${value.entries.map((e) => '${jsonEncode(e.key)}: ${_reportLine(e.value)}').join(', ')}}';
  if (value is List) return '[${value.map(_reportLine).join(', ')}]';
  return jsonEncode(value);
}

/// Read a selected commit without consulting the index, checkout contents,
/// filters, replacement objects or the network.
class _ReportTree {
  _ReportTree(this.root, this.head, this.files);
  final Directory root;
  final String head;
  final Map<String, RowData> files;
  static Future<_ReportTree> read(
    Directory root,
    String head, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    _require(RegExp(r'^[0-9a-f]{40}$').hasMatch(head));
    final tree = await _inspectGit(root, [
      '--no-replace-objects',
      'ls-tree',
      '-rlz',
      head,
    ], timeout: timeout);
    final files = <String, RowData>{};
    for (final record in tree.split('\x00')) {
      if (record.isEmpty) continue;
      final split = record.indexOf('\t');
      final [mode, _, oid, size] = record
          .substring(0, split)
          .split(RegExp(r'\s+'));
      files[record.substring(split + 1)] = {
        'mode': mode,
        'oid': oid,
        'size': int.tryParse(size) ?? 0,
      };
    }
    return _ReportTree(root, head, files);
  }

  Future<String> blob(String name, {int limit = 262144}) async {
    final entry = files[name];
    _require(
      entry != null &&
          ['100644', '100755'].contains(entry['mode']) &&
          entry['size'] <= limit,
    );
    return _inspectGit(root, [
      '--no-replace-objects',
      'cat-file',
      'blob',
      entry!['oid'],
    ]);
  }

  Future<RowData> manifest(String name) async {
    final data = loadYaml(await blob(name));
    _require(data is Map);
    return jsonDecode(jsonEncode(data)) as RowData;
  }
}

extension _AnalysisReports on _OperationsPage {
  Future<_ReportTree> reportTree() async {
    final path = app.links()[project], head = await app.checkoutHead(project);
    _require(path != null && head != null && app.links()[project] == path);
    final tree = await _ReportTree.read(Directory(path!), head!);
    _require(
      app.links()[project] == path && await app.checkoutHead(project) == head,
    );
    return tree;
  }

  Future<RowData> _snapshotFor(int group) async {
    final time = now;
    final data = <String, dynamic>{
      'project': project,
      'group': group,
      'now': time,
      'today': DateTime.fromMillisecondsSinceEpoch(
        time * 1000,
        isUtc: true,
      ).toIso8601String().substring(0, 10),
    };
    if (group == 0 || group == 4) {
      data['tasks'] = [
        for (final row in await db.rows(
          '''SELECT t.id,t.state,t.title,t.revision,t.details,m.milestone
          FROM tasks t LEFT JOIN milestone_tasks m ON m.task=t.id WHERE t.project=? ORDER BY t.id''',
          [project],
        ))
          <String, dynamic>{
            ...jsonDecode(row['details']) as RowData,
            ..._projectFields(row, [
              'id',
              'state',
              'title',
              'revision',
              'milestone',
            ]),
          },
      ];
    }
    if ([1, 2, 5, 6, 9].contains(group)) data['runs'] = await all('run');
    if (group == 2) data['ci'] = await _observations();
    if (group == 3) {
      data['tests'] = await all('test');
      data['prs'] = await all('pr');
    }
    if (group == 4 || group == 9) {
      data['orders'] = [
        for (final row in await db.rows(
          '''SELECT w.document FROM work_orders w JOIN tasks t ON w.task=t.id
          WHERE t.project=? ORDER BY w.task,w.version''',
          [project],
        ))
          jsonDecode(row['document']) as RowData,
      ];
      data['votes'] = await db.rows(
        '''SELECT d.* FROM order_decisions d JOIN tasks t ON d.task=t.id
          WHERE t.project=? ORDER BY d.task,d.version,d.stage''',
        [project],
      );
      if (group == 4) {
        data['authors'] = <String, dynamic>{
          for (final row in await db.rows(
            """SELECT target,actor FROM audit WHERE action='task.order' AND target IN
            (SELECT d.task||'/v'||d.version FROM order_decisions d JOIN tasks t ON d.task=t.id WHERE t.project=?)
            ORDER BY id""",
            [project],
          ))
            row['target']: row['actor'],
        };
      }
    }
    if (group == 5) {
      data['usage'] = await all('usage');
      data['limits'] = <String, dynamic>{
        for (final key in ['EUR', 'USD'])
          if (await get('limit', key) case final value?) key: value,
      };
    }
    if (group == 6) {
      final nodes = await all('machine');
      data['nodes'] = nodes;
      data['pairs'] = <String, dynamic>{
        for (final n in nodes) n['id']: (await get('pair', n['id']))?['state'],
      };
    }
    if (group == 9) {
      final receipts = {
        for (final row in await db.rows(
          "SELECT id,body FROM operations WHERE project=? AND kind='receipt'",
          [project],
        ))
          row['id']: row['body'],
      };
      data['receipts'] = <String, dynamic>{
        for (final j in data['runs'])
          j['id']: jsonDecode(receipts[j['id']] ?? 'null'),
      };
    }
    if (group == 7 || group == 8) {
      final tree = await reportTree();
      data['head'] = tree.head;
      final directory =
          (app.board.projects[project]!['directory'] as String? ?? '.')
              .replaceAll(RegExp(r'^[./]+|[./]+$'), '');
      final prefix = directory.isEmpty ? '' : '$directory/';
      data['files'] = <String, dynamic>{
        for (final entry in tree.files.entries)
          if (entry.key.startsWith(prefix))
            entry.key.substring(prefix.length): entry.value,
      };
      if (group == 7)
        data['spec'] = await tree.manifest('${prefix}pubspec.yaml');
    }
    return data;
  }

  Future<List<RowData>> analysis(int group) async {
    _allowed(op.isEmpty);
    late final RowData data;
    try {
      data = await _snapshotFor(group);
    } catch (_) {
      if (group != 7 && group != 8) rethrow;
      return [
        _card('Test bench open', ['Check assignment, commit and manifest.']),
      ];
    }
    final result = <RowData>[];
    for (int n = 101 + group * 10; n <= 110 + group * 10; n++) {
      final info = reports.reportDescriptions[n]!;
      final title = '$n · ${info.title}';
      try {
        final items = reports.evaluateReport(n, data);
        final absent = info.sources
            .where((s) => !reports.populated(data[s]))
            .toList();
        final status = absent.isNotEmpty
            ? 'Empty data sources · ${absent.join(', ')}'
            : items.isEmpty
            ? 'No findings'
            : 'Evaluation';
        final output = {
          'schema': 'factory.analysis.v1',
          'phase': n,
          'project': project,
          'at': data['now'],
          'head': data['head'],
          'status': status,
          'emptySources': absent,
          'items': items,
        };
        result.add(
          _card(
            title,
            [
              info.goal,
              if (items.isNotEmpty)
                '${items.length} Entries · Export completely',
              status,
              for (final row in items.take(40))
                row is String ? row : _reportLine(row),
            ],
            extra: {
              'export': const JsonEncoder.withIndent('  ').convert(output),
            },
          ),
        );
      } catch (_) {
        result.add(
          _card(title, ['Measurement incomplete · Check input data.']),
        );
      }
    }
    return result;
  }
}
