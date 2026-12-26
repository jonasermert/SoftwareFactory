part of '../factory_quality.dart';

typedef Json = Map<String, dynamic>;

const formatCheck = [
  'dart',
  'format',
  '--output=none',
  '--set-exit-if-changed',
  '.',
];

Json localProfile(Directory base, String member) {
  if (member.isEmpty ||
      p.isAbsolute(member) ||
      p.split(member).contains('..')) {
    throw const FormatException('Specify relative packet folders');
  }
  final relative = p.split(p.normalize(member)).join('/');
  final root = packageRoot(base, {'directory': relative});
  final file = File(p.join(root.path, 'pubspec.yaml'));
  if (!file.existsSync() ||
      FileSystemEntity.isLinkSync(file.path) ||
      file.lengthSync() > 262144) {
    throw const FormatException('Local pubspec.yaml Absent or inadmissible');
  }
  final manifest = loadYaml(file.readAsStringSync());
  if (manifest is! Map ||
      manifest['name'] is! String ||
      !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(manifest['name'])) {
    throw const FormatException('Checking the package name');
  }
  final deps = manifest['dependencies'];
  if (deps is! Map ||
      deps['flutter'] is! Map ||
      deps['flutter']['sdk'] != 'flutter') {
    throw const FormatException('Flutter SDK dependency missing');
  }
  final app = File(p.join(root.path, 'lib', 'main.dart')).existsSync();
  final example = p.join(root.path, 'example');
  return {
    'directory': relative,
    'name': manifest['name'],
    'type': app ? 'flutter-app' : 'flutter-package',
    'test_example':
        !app &&
        !FileSystemEntity.isLinkSync(example) &&
        File(p.join(example, 'pubspec.yaml')).existsSync() &&
        Directory(p.join(example, 'test')).existsSync(),
  };
}

/// Factory profiles use Dart unless the caller explicitly requests the
/// reference plan. Ordinary Flutter and Dart profiles keep their own SDK.
List<Command> profilePlan(
  Json profile, {
  bool preview = false,
  List<List<String>> suites = const [],
  String python = 'python3',
  bool? dartFactory,
  bool offline = false,
}) {
  dartFactory ??= profile['type'] == 'warp-factory';
  if (offline && !dartFactory)
    throw const FormatException(
      'Offline resolution requires a Dart Factory check',
    );
  final kind = profile['type'] as String;
  final sdk = kind.split('-').first;
  final folder = profile['directory'] as String? ?? '.';
  final example = p.posix.normalize(p.posix.join(folder, 'example'));
  final focused = profile['focused_tests'] ?? [];
  if (focused is! List ||
      !focused.every(
        (path) =>
            path is String &&
            RegExp(r'^test/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+_test\.dart$')
                .hasMatch(path),
      )) {
    throw const FormatException('Invalid test pathways');
  }
  if (preview && !kind.endsWith('-package'))
    throw const FormatException('Package Preview Requires a Package');
  if (dartFactory) {
    if (kind != 'warp-factory')
      throw const FormatException(
        'Dart self-check requires a Factory checkout',
      );
    return [
      Command('.', [
        'flutter',
        'pub',
        'get',
        '--enforce-lockfile',
        if (offline) '--offline',
      ]),
      Command('.', [
        'dart',
        'run',
        'packages/factory_cli/bin/factory.dart',
        'sync',
      ]),
      for (final action in ['audit', 'sync'])
        Command('.', [
          'dart',
          'run',
          'packages/factory_server/bin/factory_server.dart',
          'knowledge',
          action,
        ]),
      Command('.', [
        'dart',
        'analyze',
        'extensions',
        'packages',
        'tools',
        'apps/factory_windows/lib',
      ]),
      Command('.', ['dart', 'test', 'tools/test']),
      for (final member in factoryDartTestPackages)
        Command(member, ['dart', 'test']),
      Command('.', ['dart', 'run', 'tools/check_dart_desktop.dart']),
    ];
  }
  if (kind == 'warp-factory') {
    // These are checks of the selected factory checkout. Keep its regression
    // suite in the plan until the final parity gate permits removal.
    return [
      Command('.', [python, '-m', 'scripts.sync']),
      for (final action in ['audit', 'sync'])
        Command('.', [python, '-m', 'scripts.knowledge', action]),
      Command('.', [python, '-m', 'unittest', 'discover', '-s', 'tests']),
    ];
  }
  if (!['dart', 'flutter'].contains(sdk))
    throw const FormatException('Unknown SDK');
  final steps = [
    Command(folder, [sdk, '--version']),
    Command(folder, [sdk, 'pub', 'get']),
    if (profile['test_example'] == true)
      Command(example, ['flutter', 'pub', 'get']),
    Command(folder, formatCheck),
    Command(folder, [sdk, 'analyze', '--fatal-infos']),
    for (final args in suites) Command(folder, args),
    Command(folder, [sdk, 'test', if (sdk == 'flutter') '--coverage']),
    if (profile['test_example'] == true) Command(example, ['flutter', 'test']),
  ];
  if (focused.isNotEmpty)
    steps.insert(
      steps.length - 1,
      Command(folder, [sdk, 'test', ...focused.cast<String>()]),
    );
  if (preview) steps.add(Command(folder, [sdk, 'pub', 'publish', '--dry-run']));
  return steps;
}

(String, String) diagnose(List<String> argv, String status) {
  if (['blocked', 'cancelled', 'timeout'].contains(status))
    return (
      status,
      'Clearing the environment or demolition. No automatic repetition.',
    );
  if (argv.first == 'dart' && argv.elementAtOrNull(1) == 'format')
    return ('format', 'reproduce format deviation and repeat format check.');
  if (argv.contains('analyze'))
    return (
      'analysis',
      'Cut down first analyzer finding and correct it without new exceptions.',
    );
  if (argv.contains('pub'))
    return (
      'dependencies',
      'Check SDK boundaries, resolution and network. Release changes.',
    );
  if (argv.contains('test') || argv.contains('unittest'))
    return (
      'test',
      'Repeat single test, safeguard regression and restart the entire suite.',
    );
  if (argv.contains('build'))
    return (
      'build',
      'Reproduction of first build errors with SDK and target platform.',
    );
  return ('unknown', 'Manually check for cause.');
}
