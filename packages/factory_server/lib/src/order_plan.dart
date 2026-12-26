part of '../factory_server.dart';

bool _hasSdk(String sdk) {
  final paths = (Platform.environment['PATH'] ?? '').split(
    Platform.isWindows ? ';' : ':',
  );
  return paths.where((dir) => dir.isNotEmpty).any((dir) {
    for (final ext in Platform.isWindows ? ['.exe', '.bat', '.cmd'] : ['']) {
      final file = File(p.join(dir, '$sdk$ext'));
      if (file.existsSync() &&
          (Platform.isWindows || file.statSync().mode & 0x49 != 0))
        return true;
    }
    return false;
  });
}

/// Simulation only reads the registered profile and trusted routing blueprint.
/// Never execute command text, user-provided tests, or checkout contents.
RowData simulateOrder(
  RowData doc,
  RowData profile,
  Map blueprint, {
  bool? dartFactory,
  bool Function(String) hasSdk = _hasSdk,
}) {
  final routing = RowData.from(profile)
    ..removeWhere(
      (key, _) => {'id', 'available', 'archived', 'private'}.contains(key),
    );
  if (routing['directory'] == '.') routing.remove('directory');
  final stages = blueprint['stages'] as Map;
  final kind = routing['type'] as String, sdk = kind.split('-').first;
  if (dartFactory == true) _require(kind == 'warp-factory');
  final scope = (doc['scope'] as String).toLowerCase(),
      limits = (doc['limits'] as String).toLowerCase(),
      tests = (doc['tests'] as String).toLowerCase();
  final intent = [
    'title',
    'goal',
    'scope',
    'criteria',
  ].map((k) => doc[k]).join('\n').toLowerCase();
  final workers = <RowData>[],
      checks = <RowData>[],
      conflicts = <String>[],
      sdks = <String>{};
  void step(String key, String reason) =>
      workers.add({'name': stages[key]['worker'], 'reason': reason});
  void check(String name, String reason) =>
      checks.add({'name': name, 'reason': reason});
  bool matches(String re, String text) =>
      RegExp(re, unicode: true).hasMatch(text);
  final docs = matches(
    r'\.mdx?\b|\b(markdown|doku|dokumentation|documentation|readme)\b',
    scope,
  );
  final paths = scope.replaceAll(RegExp(r'\S+\.mdx?\b'), '');
  final code = matches(
    r'\.(dart|py|tsx?|jsx?|yaml|json|rules|sh|kt)\b|\b(quellcode|code|implementierung|backend|frontend|widget|api|logik)\b',
    paths,
  );
  final only = matches(
    r'\b(nur|ausschließlich|only) (die )?(doku\w*|markdown|readme)|docs?-only|(?:markdown|documentation|readme) only',
    '$scope\n$limits',
  );
  final sensitive = RegExp(
    r'\b(auth\w*|login|zugriffsrechte|data access|privacy|datenschutz|sensitive operations|anmeldung|identity|identität|passw\w*|permissions?|berechtigung\w*|rollen?|zugriff\w*|datenzugriff\w*|security|sicherheit\w*|secrets?|tokens?|abhängigkei\w*|dependenc\w*|pubspec|package-lock|firestore|oauth\w*|verschlüsselung|signierung|credentials?)\b',
  ).firstMatch(intent);
  final writing = docs && (only || !code);
  if (only &&
      (code ||
          !docs ||
          matches(
            r'\.(dart|py|tsx?|jsx?|yaml|json|rules)\b',
            doc['goal'].toLowerCase(),
          )))
    conflicts.add(
      'Only documentation required. Reconcile scope and code changes.',
    );
  if (writing &&
      matches(r'\b(flutter|dart) (test|analyze|pub|format)\b', tests))
    conflicts.add(
      'Documentation route without SDK test contradicts the required SDK tests.',
    );
  if (matches(
    r'\b(keine? tests?|ohne tests?|no tests?|skip tests?)\b',
    '$limits\n$tests',
  ))
    conflicts.add('Test waiver contradicts the necessary tests.');
  if (sensitive != null &&
      !writing &&
      matches(r'keine sicherheitsprüfung|skip security|ohne security', limits))
    conflicts.add('Security testing required for sensitive changes.');
  if (matches(r'\b(veröffentlichen|publish|release durchführen)\b', intent) &&
      matches(
        r'keine veröffentlichung|no release|do not publish|no publication|or publish releases|nicht veröffentlichen',
        "$limits\n${routing['scope'].toLowerCase()}",
      ))
    conflicts.add('Compare publication with project boundaries.');
  step(blueprint['start']['to'], 'Checking repository and order limits.');
  for (final (stage, pattern, reason) in [
    (
      'research',
      r'technisch unklar|machbarkeit|technical uncertainty',
      'Clarifying technical uncertainty.',
    ),
    (
      'product',
      r'produktverhalten unklar|ambiguous behavior',
      'Clarifying product behaviour.',
    ),
    (
      'architecture',
      r'architektur|architecture|public api|öffentliche api',
      'Architecture or public API affected.',
    ),
    (
      'ux',
      r'\b(ui|ux|widget|layout|screen|oberfläche|design)\b',
      'Check the change of surface.',
    ),
    (
      'backend',
      r'\b(backend|datenbank|datenmodell|servicevertrag|database|api)\b',
      'Checking data or service contract.',
    ),
  ]) {
    if (!writing && matches(pattern, intent)) step(stage, reason);
  }
  step('spec', 'Record acceptance criteria and wait for human release.');
  final route = writing
      ? 'write-docs'
      : sdk == 'warp'
      ? 'implement'
      : 'implement-$sdk';
  _require(
    (stages['spec']['to'] as List).any((edge) => edge['stage'] == route),
  );
  step(
    route,
    writing ? 'Scope of documentation limited.' : 'Code in profile $kind.',
  );
  if (docs)
    check(
      'Markdown and Links',
      'Modified paths, internal references and scope check.',
    );
  if (!writing) {
    step('quality', 'Test results tested for acceptance criteria.');
    const reasons = {
      '--version': 'SDK-Version feststellen.',
      'pub': 'Dissolve dependencies.',
      'format': 'Check format without changes.',
      'analyze': 'Perform static analysis.',
      'test': 'Checking regressions in the project.',
      'run': 'Checking workspace configuration and behavior.',
      '-m': 'Checking factory configuration and behavior.',
    };
    for (final command in profilePlan(
      routing,
      python: 'python',
      dartFactory: dartFactory,
    )) {
      final args = command.argv;
      if (['flutter', 'dart'].contains(args.first)) sdks.add(args.first);
      check("${command.cwd} · ${args.join(' ')}", reasons[args[1]]!);
    }
    if (sdk == 'dart' && matches(r'\bflutter\b', '$scope\n$tests'))
      conflicts.add('Flutter Requirement Does Not Fit with Pure Dart Profile.');
    if (sensitive != null) {
      step(
        'security',
        'Safety related change (${sensitive[0]}) Testing for successful QA.',
      );
      check(
        'Safety assessment',
        'Check permissions, trust limits and negative tests on the same commit.',
      );
    }
  }
  step('review', 'Compare evidence and scope with the released specification.');
  return {
    'plan': {
      'schema': 'softwarefactory.order-plan.v1',
      'approved': false,
      'order': {
        for (final k in [
          'taskId',
          'taskRevision',
          'version',
          'sha256',
          'commit',
        ])
          k: doc[k],
      },
      'profile': {
        'key': doc['project'],
        'type': kind,
        'sha256': _orderHash(routing),
      },
      'workers': workers,
      'checks': checks,
      'requestedTests': doc['tests'],
      'conflicts': conflicts,
      'requiredSdks': sdks.toList(),
    },
    'missingSdks': [
      for (final sdk in sdks)
        if (!hasSdk(sdk)) sdk,
    ],
  };
}
