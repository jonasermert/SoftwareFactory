import 'dart:io';
import 'package:yaml/yaml.dart';
import 'git_origin.dart';

String _join(String base, String relative) =>
    '$base${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}';

bool _inside(String base, String path) =>
    path == base ||
    path.startsWith(
      base.endsWith(Platform.pathSeparator)
          ? base
          : '$base${Platform.pathSeparator}',
    );

Map _yaml(String path) {
  final value = loadYaml(File(path).readAsStringSync());
  if (value is! Map) throw const FormatException('Expected YAML mapping');
  return value;
}

Object? _plain(Object? value) {
  if (value is Map) {
    return {for (final entry in value.entries) entry.key: _plain(entry.value)};
  }
  if (value is List) return value.map(_plain).toList();
  return value;
}

Directory packageRoot(Directory root, Map<String, Object?> profile) {
  final base = root.resolveSymbolicLinksSync();
  final relative = profile['directory'] as String? ?? '.';
  if (relative == '.') return Directory(base);
  if (!RegExp(r'^[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*$').hasMatch(relative) ||
      relative.contains(RegExp(r'[\r\n]'))) {
    throw const FormatException('Invalid package folder');
  }
  final path = _join(base, relative);
  final dir = Directory(path);
  if (!dir.existsSync() ||
      dir.resolveSymbolicLinksSync() != path ||
      !_inside(base, path)) {
    throw const FormatException('Package folder missing or linked');
  }
  return dir;
}

String _name(FileSystemEntity entity) =>
    entity.path.split(Platform.pathSeparator).last;

List<FileSystemEntity> _children(Directory dir, {bool recursive = false}) =>
    dir.existsSync()
        ? dir.listSync(recursive: recursive, followLinks: false)
        : [];

// Directories are fixed by the trusted Dart plan, never the target checkout.
const factoryDartTestPackages = [
  'packages/factory_core',
  'packages/factory_cli',
  'packages/factory_quality',
  'extensions/factory_reports',
  'packages/factory_browser',
  'packages/factory_server',
];

int _dartTestFiles(Directory root) {
  var count = 0;
  for (final member in [
    'tools',
    ...factoryDartTestPackages,
    'apps/factory_dashboard',
  ]) {
    final path = _join(root.path, '$member/test');
    final dir = Directory(path);
    if (FileSystemEntity.typeSync(path, followLinks: false) ==
        FileSystemEntityType.notFound)
      continue;
    if (FileSystemEntity.isLinkSync(path) ||
        !dir.existsSync() ||
        dir.resolveSymbolicLinksSync() != path) {
      throw const FormatException('Linked Factory test directory');
    }
    count +=
        _children(dir, recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('_test.dart'))
            .length;
  }
  return count;
}

Map<String, Object?> inspectCheckout(
  Directory checkout,
  Map<String, Object?> profile, {
  bool dartFactory = true,
}) {
  final root = packageRoot(checkout, profile);
  final base = root.path;
  if (profile['type'] == 'warp-factory') {
    final definition = _yaml(_join(base, 'factory/factory.yaml'));
    if (definition['name'] != profile['name']) {
      throw const FormatException('Unexpected factory');
    }
    return {
      'type': 'warp-factory',
      'tests':
          dartFactory
              ? _dartTestFiles(root)
              : _children(Directory(_join(base, 'tests')))
                  .whereType<File>()
                  .where(
                    (f) =>
                        _name(f).startsWith('test_') && f.path.endsWith('.py'),
                  )
                  .length,
    };
  }
  for (final relative in (profile['required'] as List? ?? const [])) {
    final file = File(_join(base, relative as String));
    if (!file.existsSync() || !_inside(base, file.resolveSymbolicLinksSync())) {
      throw FormatException(
        'Project file missing or outside the project: $relative',
      );
    }
  }
  final package = _yaml(_join(base, 'pubspec.yaml'));
  final deps = (package['dependencies'] as Map?) ?? {};
  final family = deps.containsKey('flutter') ? 'flutter' : 'dart';
  final isApp =
      File(_join(base, 'lib/main.dart')).existsSync() ||
      (family == 'dart' &&
          package['publish_to'] == 'none' &&
          _children(
            Directory(_join(base, 'bin')),
          ).whereType<File>().any((f) => f.path.endsWith('.dart')));
  final kind = '$family-${isApp ? 'app' : 'package'}';
  if (profile['type'] != kind || profile['name'] != package['name']) {
    throw const FormatException('Project type or package name does not match');
  }
  return {
    'type': kind,
    'directory': profile['directory'] ?? '.',
    'sdk': _plain(package['environment']),
    'dependencies': deps.keys.cast<String>().toList()..sort(),
    'tests':
        _children(
          Directory(_join(base, 'test')),
          recursive: true,
        ).whereType<File>().where((f) => f.path.endsWith('_test.dart')).length,
    'layout':
        _children(
            Directory(_join(base, 'lib')),
          ).whereType<Directory>().map(_name).toList()
          ..sort(),
    'platforms': [
      for (final p in ['android', 'ios', 'web', 'linux', 'macos', 'windows'])
        if (Directory(_join(base, p)).existsSync()) p,
    ],
  };
}

Future<Map<String, Object?>> identifyCheckout(
  Directory root,
  Map<String, Object?> profile, {
  bool dartFactory = true,
}) async {
  final repository = profile['repository'] as String;
  await verifyGitOrigin(root, repository);
  return {
    'repository': repository,
    'head': await checkoutGit(root, ['rev-parse', 'HEAD']),
    ...inspectCheckout(root, profile, dartFactory: dartFactory),
  };
}

/// Inspect a project for the Dart operator and server. Factory projects count
/// the same bounded set of Dart test directories as the native quality plan.
/// Reference evidence uses [identifyCheckout] with `dartFactory: false`.
Future<Map<String, Object?>> identifyDartCheckout(
  Directory root,
  Map<String, Object?> profile,
) => identifyCheckout(root, profile, dartFactory: true);
