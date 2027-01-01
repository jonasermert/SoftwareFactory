part of '../../factory_server.dart';

Future<int> _trialExec(
  String tool,
  List<String> args,
  Directory cwd,
  int seconds, {
  Map<String, String> environment = const {},
  StringBuffer? output,
  void Function(List<int>, {required bool isError})? onBytes,
}) async {
  final env = checkEnvironment(Platform.environment)..addAll(environment);
  if (['dart', 'flutter'].contains(p.basenameWithoutExtension(tool))) {
    env.remove('FLUTTER_ROOT');
    env['PATH'] = [
      p.dirname(tool),
      env['PATH'] ?? '',
    ].join(Platform.isWindows ? ';' : ':');
  }
  final command = Command('.', [tool, ...args]);
  return LocalProcesses(
    (s, {required isError}) {
      output?.write(s);
    },
    onBytes: onBytes,
    environment: env,
    inherit: false,
  ).run(command, cwd, Duration(seconds: seconds), Cancellation());
}

/// Only operate on detached, independent object stores. Do not copy hooks,
/// local configuration or changes from the working directory.
Future<Directory> _isolatedCopy(
  Directory source,
  String head,
  Directory temp,
  String name, {
  bool historical = false,
  List<File> patches = const [],
}) async {
  _sha(head);
  _allowed(historical || patches.isEmpty);
  final revision = historical ? head : 'HEAD';
  _allowed(
    await _inspectGit(source, [
          'rev-parse',
          '--verify',
          '$revision^{commit}',
        ]) ==
        head,
  );
  final target = Directory(p.join(temp.path, name));
  final git = _tool(Platform.isWindows ? 'git.exe' : 'git');
  _allowed(git != null);
  for (final args in [
    [
      'clone',
      if (historical) '--no-local' else ...['--local', '--no-hardlinks'],
      '--no-checkout',
      '--',
      source.absolute.path,
      target.path,
    ],
    ['-C', target.path, 'checkout', '--detach', head],
    for (final patch in patches)
      [
        '-C',
        target.path,
        'apply',
        '--index',
        '--',
        patch.resolveSymbolicLinksSync(),
      ],
  ]) {
    final exit = await _trialExec(
      git!,
      [
        '--no-replace-objects',
        '-c',
        'core.hooksPath=${p.join(temp.path, 'no-hooks')}',
        '-c',
        'core.fsmonitor=false',
        ...args,
      ],
      temp,
      90,
      environment: {
        'GIT_NO_LAZY_FETCH': '1',
        'GIT_TERMINAL_PROMPT': '0',
        'GIT_CONFIG_NOSYSTEM': '1',
        'GIT_CONFIG_GLOBAL': Platform.isWindows ? 'NUL' : '/dev/null',
      },
    );
    _allowed(exit == 0);
  }
  _allowed(await _inspectGit(target, ['rev-parse', 'HEAD']) == head);
  return Directory(target.resolveSymbolicLinksSync());
}

Map<String, String> _manifestHashes(Directory source) {
  final hashes = <String, String>{};
  for (final name in [
    'pubspec.yaml',
    'pubspec.lock',
    'pubspec_overrides.yaml',
  ]) {
    final file = File(p.join(source.path, name));
    if (file.existsSync() && !FileSystemEntity.isLinkSync(file.path)) {
      hashes[name] = sha256.convert(file.readAsBytesSync()).toString();
    }
  }
  return hashes;
}

typedef TrialExecutor = Future<int> Function(
  Directory directory,
  List<String> args,
);

Future<RowData> consumerTrial(
  RowData plan,
  Directory consumer,
  Directory provider,
  Map<String, Map<String, Object?>> profiles, {
  TrialExecutor? execute,
}) async {
  final roots = {'consumer': consumer, 'provider': provider};
  final originals = <String, Directory>{};
  for (final side in roots.keys) {
    final profile = profiles[plan[side]];
    _allowed(profile != null && profile['available'] != false);
    await verifyGitOrigin(roots[side]!, profile!['repository'] as String);
    originals[side] = packageRoot(roots[side]!, profile);
  }
  Map hashes() => {
    for (final e in originals.entries) e.key: _manifestHashes(e.value),
  };
  final before = hashes();
  final app = profiles[plan['consumer']]!, lib = profiles[plan['provider']]!;
  final flutter = (app['type'] as String).startsWith('flutter');
  final tool = _tool(
    flutter
        ? (Platform.isWindows ? 'flutter.bat' : 'flutter')
        : (Platform.isWindows ? 'dart.exe' : 'dart'),
  );
  final output = <String, dynamic>{
    'plan': _orderHash(plan),
    'steps': <String, dynamic>{},
  };
  try {
    for (final mode in ['base', 'candidate']) {
      final temp = await Directory.systemTemp.createTemp('factory-consumer-');
      try {
        final source = packageRoot(
          await _isolatedCopy(consumer, plan['consumerHead'], temp, 'source'),
          app,
        );
        final dependency = packageRoot(
          await _isolatedCopy(provider, plan['providerHead'], temp, 'provider'),
          lib,
        );
        if (mode == 'candidate') {
          final override = File(p.join(source.path, 'pubspec_overrides.yaml'));
          _allowed(
            FileSystemEntity.typeSync(override.path, followLinks: false) ==
                FileSystemEntityType.notFound,
          );
          await override.create(exclusive: true);
          // JSON is a YAML subset and safely quotes Windows paths.
          await override.writeAsString(
            jsonEncode({
              'dependency_overrides': {
                lib['name']: {'path': dependency.path},
              },
            }),
          );
        }
        final selected = (plan['widgetTests'] as List? ?? []).cast<String>();
        _allowed(selected.length <= 50);
        for (final name in selected) {
          _allowed(
            name.startsWith('test/') &&
                name.endsWith('_test.dart') &&
                !name.split('/').any({'', '.', '..'}.contains) &&
                !name.contains('\\') &&
                (!Platform.isWindows ||
                    !RegExp(r'[&|<>^%!"\r\n]').hasMatch(name)),
          );
          final file = File(p.join(source.path, name));
          _allowed(
            file.existsSync() &&
                p.equals(file.resolveSymbolicLinksSync(), file.path) &&
                p.isWithin(source.path, file.path),
          );
        }
        output[mode] = 'passed';
        final steps = <String, String>{};
        output['steps'][mode] = steps;
        for (final args in [
          ['pub', 'get', '--offline'],
          ['test', ...selected],
        ]) {
          try {
            if (execute == null && tool == null)
              throw const ProcessException('sdk', []);
            final code = execute == null
                ? await _trialExec(tool!, args, source, 600)
                : await execute(source, args);
            steps[args.first] = code == 0 ? 'passed' : 'failed';
            if (code != 0) {
              output[mode] = 'failed';
              break;
            }
          } on Object catch (error) {
            if (error is! TimeoutException && error is! ProcessException)
              rethrow;
            steps[args.first] = 'missing';
            output[mode] = 'missing';
            break;
          }
        }
      } finally {
        await temp.delete(recursive: true);
      }
    }
    return output;
  } finally {
    _allowed(
      const DeepCollectionEquality().equals(before, hashes()),
      'Original modified',
    );
  }
}

String consumerVerdict(String a, String b) => switch ((a, b)) {
  ('missing', _) || (_, 'missing') => 'Open',
  ('passed', 'failed') => 'Regression',
  ('passed', 'passed') => 'Stable',
  ('failed', 'passed') => 'Fixed',
  ('failed', 'failed') => 'Baseline already failed',
  _ => throw const Denied(400, 'Check input.'),
};

RowData _consumerPlan(
  Map<String, RowData> projects,
  String consumer,
  String provider,
) => {
  'consumer': consumer,
  'provider': provider,
  'consumerHead': projects[consumer]!['commit'],
  'providerHead': projects[provider]!['commit'],
};

String _literal(dynamic value) {
  if (value == null) return 'None';
  if (value is bool) return value ? 'True' : 'False';
  if (value is String)
    return "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";
  if (value is Map)
    return "{${value.entries.map((e) => '${_literal(e.key)}: ${_literal(e.value)}').join(', ')}}";
  if (value is List) return "[${value.map(_literal).join(', ')}]";
  return value.toString();
}

extension _ConsumerPanels on _OperationsPage {
  Future<List<RowData>> consumers() async {
    final projects = await packageCatalog();
    final cards = <RowData>[];
    var imported = false;
    for (final edge in api.packageLinks(projects)) {
      final String key = edge['consumer'];
      if (edge['provider'] != project || !edge['direct'] || key == project)
        continue;
      final plan = _consumerPlan(projects, key, project),
          digest = _orderHash(plan);
      if (op == 'result' && ref == digest) {
        final row = objectField();
        _allowed(
          row['plan'] == digest &&
              ['base', 'candidate'].every(
                (side) => ['passed', 'failed', 'missing'].contains(row[side]),
              ),
        );
        _allowed(
          await app.checkoutHead(key) == plan['consumerHead'] &&
              await app.checkoutHead(project) == plan['providerHead'],
        );
        imported = true;
        await save('consumerSteps', digest, row['steps'] ?? {});
        await save(
          'consumer',
          digest,
          _projectFields(row, ['base', 'candidate']),
        );
      }
      final row = await get('consumer', digest);
      cards.add(
        _report(
          key,
          plan,
          [
            _literal(await stored('consumerSteps', digest) ?? {}),
            plan['consumerHead'],
            plan['providerHead'],
            'Isolated path override · pub get --offline · test',
            row == null
                ? 'Open'
                : consumerVerdict(row['base'], row['candidate']),
          ],
          actions: [
            if (operator)
              _choice('Assignment of report', 'result', digest, {
                'Enter JSON': 'Plan, base and candidate',
              }),
          ],
        ),
      );
    }
    _allowed(op.isEmpty || imported);
    return cards;
  }
}
