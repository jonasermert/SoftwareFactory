part of '../../factory_server.dart';

RowData _choice(
  String label,
  String op, [
  String ref = '',
  RowData inputs = const {},
  RowData fixed = const {},
]) => _button(label, op, ref, inputs, fixed);

RowData _report(
  String title,
  Object? data,
  List<Object?> lines, {
  List<RowData> actions = const [],
}) => _card(
  title,
  lines,
  actions: actions,
  extra: {'export': _prettyJSON.convert(data)},
);

extension _StoredExtensions on _Records {
  Future<dynamic> stored(String kind, String key) async {
    final rows = await db.rows(
      'SELECT body FROM operations WHERE project=? AND kind=? AND id=?',
      [project, kind, key],
    );
    return rows.isEmpty ? null : jsonDecode(rows.single['body']);
  }

  Future<String> keepVersion(String kind, RowData value) async {
    final key = _orderHash(value);
    if (await get(kind, key) == null) await save(kind, key, value);
    return key;
  }

  Future<List<RowData>> latestOrders() async => [
    for (final row in await db.rows(
      '''SELECT w.document FROM work_orders w JOIN tasks t ON w.task=t.id
      WHERE t.project=? AND w.version=(SELECT max(version) FROM work_orders WHERE task=t.id) ORDER BY t.id''',
      [project],
    ))
      verifyOrder(jsonDecode(row['document'])),
  ];
  Future<String> sourceBinding(RowData doc) async {
    final source = (await all('sources'))
        .firstWhereOrNull((v) => v['order'] == doc['sha256']);
    return _orderHash([
      doc['sha256'],
      source == null ? null : _orderHash(source),
    ]);
  }
}

const _extensionPages = {
  'p71': '71 · Source list',
  'p72': '72 · Worker context',
  'p73': '73 · Mandatory questions',
  'p74': '74 · Transfer chain',
  'p75': '75 · Routing samples',
  'p76': '76 · Test equipment',
  'p77': '77 · Device matrix',
  'p78': '78 · Golden comparison',
  'p79': '79 · Layout and access',
  'p80': '80 · Flutter measurement series',
  'p81': '81 · Package relations',
  'p82': '82 · Dart API comparison',
  'p83': '83 · Consumer sample',
  'p84': '84 · SDK-Matrix',
  'p85': '85 · Migration plan',
  'p86': '86 · Responsibilities',
  'p87': '87 · Review assignment',
  'p88': '88 · Review threads',
  'p89': '89 · Derogations',
  'p90': '90 · My inbox',
  'p91': '91 · Availability targets',
  'p92': '92 · Disturbances',
  'p93': '93 · Storage and storage',
  'p94': '94 · Profile removal',
  'p95': '95 · Disturbance samples',
  'p96': '96 · Project onboarding',
  'p97': '97 · Flutter-Pilot',
  'p98': '98 · Package pilot',
  'p99': '99 · Transfer of operations',
  'p100': '100 · Total acceptance',
};

extension _ExtensionPanels on _OperationsPage {
  RowData objectField([String key = 'Enter JSON']) =>
      jsonDecode(fields[key]) as RowData;

  Future<_ReportTree?> linkedTree() async {
    if (app.links()[project] == null || await app.checkoutHead(project) == null)
      return null;
    return reportTree();
  }

  Future<List<RowData>> extensionPanel(String page) {
    if (op.isNotEmpty) requireRole();
    return switch (page) {
      'p71' => sourceList(),
      'p72' => workerContext(),
      'p73' => mandatoryQuestions(),
      'p74' => transferChain(),
      'p75' => routingSamples(),
      'p76' => equipment(),
      'p77' => deviceMatrix(),
      'p78' => golden(),
      'p79' => layoutProfiles(),
      'p80' => measurements(),
      'p81' => packageRelations(),
      'p82' => apiComparison(),
      'p83' => consumers(),
      'p84' => sdkComparison(),
      'p85' => migrationPlan(),
      'p86' => responsibility(),
      'p87' => assignReviews(),
      'p88' => reviewThreads(),
      'p89' => derogations(),
      'p90' => personalInbox(),
      'p91' => objectives(),
      'p92' => incidents(),
      'p93' => evidenceStorage(),
      'p94' => profileSample(),
      'p95' => drills(),
      'p96' => onboarding(),
      'p97' => flutterPilot(),
      'p98' => packagePilot(),
      'p99' => handover(),
      'p100' => phaseAcceptance(),
      'merge_view' => mergeView(),
      'project_stats' => projectStats(),
      'rehearsal' => rehearsalReview(),
      _ => throw const Denied(400, 'Check input.'),
    };
  }
}
