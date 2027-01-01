part of '../../factory_server.dart';

typedef ToolchainExecutor = Future<int> Function(
  Directory project,
  List<String> argv,
  Map<String, String> environment,
);

List<int> _stableVersion(String text) {
  _allowed(RegExp(r'^[0-9]{1,6}(?:\.[0-9]{1,6}){2}$').hasMatch(text));
  return text.split('.').map(int.parse).toList();
}

int _compareVersion(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    final delta = a[i].compareTo(b[i]);
    if (delta != 0) return delta;
  }
  return 0;
}

bool acceptsStable(String version, String requirement) {
  final actual = _stableVersion(version);
  if (requirement == 'any') return true;
  var result = true;
  for (final term in requirement.trim().split(RegExp(r'\s+'))) {
    final match = RegExp(r'^(\^|>=|<=|>|<)?([0-9.]+)$').firstMatch(term);
    _allowed(match != null);
    final expected = _stableVersion(match![2]!);
    final [major, minor, patch] = expected;
    final upper = major != 0
        ? [major + 1, 0, 0]
        : minor != 0
        ? [0, minor + 1, 0]
        : [0, 0, patch + 1];
    final cmp = _compareVersion(actual, expected);
    final accepted = switch (match[1]) {
      '^' => cmp >= 0 && _compareVersion(actual, upper) < 0,
      '>=' => cmp >= 0,
      '<=' => cmp <= 0,
      '>' => cmp > 0,
      '<' => cmp < 0,
      _ => cmp == 0,
    };
    result = result && accepted;
  }
  return result;
}

class _FlutterInstall {
  _FlutterInstall(this.root, this.lock);
  final Directory root;
  final RowData lock;
  String get dart => p.join(
    root.path,
    'bin',
    'cache',
    'dart-sdk',
    'bin',
    Platform.isWindows ? 'dart.exe' : 'dart',
  );
  String get snapshot =>
      p.join(root.path, 'bin', 'cache', 'flutter_tools.snapshot');
  String get flutter => lock['flutter'];
  static _FlutterInstall read(String value) {
    final i = value.indexOf('=');
    _allowed(
      i > 0 && RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(value.substring(0, i)),
    );
    final folder = value.substring(i + 1);
    _allowed(p.isAbsolute(folder));
    final dir = Directory(Directory(folder).resolveSymbolicLinksSync());
    final meta = _toolJson(
      File(p.join(dir.path, 'bin', 'cache', 'flutter.version.json')),
    );
    final sdk = _FlutterInstall(dir, {
      'origin': value.substring(0, i),
      'flutter': meta['frameworkVersion'],
      'dart': meta['dartSdkVersion'],
      'revision': meta['frameworkRevision'],
      'os': _platformName,
      'arch': _architecture,
    });
    _stableVersion(sdk.flutter);
    _stableVersion(sdk.lock['dart']);
    _sha(sdk.lock['revision']);
    for (final path in [sdk.dart, sdk.snapshot]) {
      final file = File(path);
      _allowed(
        file.existsSync() &&
            p.isWithin(dir.path, file.resolveSymbolicLinksSync()),
      );
    }
    return sdk;
  }

  Map<String, String> environment(Directory project, Directory cache) {
    final key = _digest(project.path + lab.canonicalEvidenceJson(lock));
    final folder = p.join(cache.path, key);
    return {
      for (final e in Platform.environment.entries)
        if (const {
          'HOME',
          'USERPROFILE',
          'APPDATA',
          'LOCALAPPDATA',
          'SYSTEMROOT',
          'WINDIR',
          'TMP',
          'TEMP',
          'TMPDIR',
          'LANG',
          'JAVA_HOME',
          'COMSPEC',
        }.contains(e.key.toUpperCase()))
          e.key: e.value,
      'PATH': [
        p.join(root.path, 'bin'),
        p.dirname(dart),
        Platform.environment['PATH'] ?? '',
      ].join(Platform.isWindows ? ';' : ':'),
      'FLUTTER_ROOT': root.path,
      'PUB_CACHE': p.join(folder, 'pub'),
      'GRADLE_USER_HOME': p.join(folder, 'gradle'),
      'CI': 'true',
      'DART_SUPPRESS_ANALYTICS': 'true',
    };
  }
}

RowData _toolJson(File file) =>
    decodeUniqueJson(_featureText(file, 262144)) as RowData;

RowData _sdkRequirements(Directory project, String manifest) {
  final spec = loadYaml(manifest);
  final env = spec['environment'];
  _allowed(env is Map && env['sdk'] is String);
  final pins = <String>{};
  for (final (name, key) in [
    ('.fvmrc', 'flutter'),
    ('.fvm/fvm_config.json', 'flutterSdkVersion'),
  ]) {
    final file = File(p.join(project.path, p.fromUri(name)));
    if (name.startsWith('.fvm/') &&
        _featureType(file.parent.path) != FileSystemEntityType.notFound) {
      _allowed(_unlinked(file.parent));
    }
    if (_featureType(file.path) != FileSystemEntityType.notFound) {
      final String pin = _toolJson(file)[key];
      _stableVersion(pin);
      pins.add(pin);
    }
  }
  _allowed(pins.length <= 1, 'Contradictory FVM versions');
  return {
    'fvm': pins.firstOrNull,
    'dart': env['sdk'],
    'flutter': env['flutter'] ?? 'any',
  };
}

Future<int> _runToolchain(
  Directory project,
  List<String> argv,
  Map<String, String> environment,
) => LocalProcesses(
  (_, {required isError}) {},
  environment: environment,
  inherit: false,
).run(Command('.', argv), project, const Duration(minutes: 20), Cancellation());

Future<RowData> resolveToolchains(
  List<Directory> projects,
  List<String> entries,
  File lockFile, {
  File? hostOrigins,
  Directory? cache,
  bool build = false,
  ToolchainExecutor execute = _runToolchain,
}) async {
  _allowed(projects.length == 2 && entries.isNotEmpty);
  final roots = [
    for (final project in projects)
      Directory(project.resolveSymbolicLinksSync()),
  ];
  bool inside(Directory a, Directory b) =>
      p.equals(a.path, b.path) || p.isWithin(a.path, b.path);
  _allowed(
    !inside(roots.first, roots.last) && !inside(roots.last, roots.first),
  );
  final sdks = entries.map(_FlutterInstall.read).toList();
  for (final root in roots) {
    _allowed(!sdks.any((s) => inside(s.root, root) || inside(root, s.root)));
  }
  final policy = hostOrigins == null ? null : _toolJson(hostOrigins);
  final host = '$_platformName/$_architecture';
  final origins = policy?[host];
  _allowed(
    policy == null ||
        origins is List &&
            origins.isNotEmpty &&
            origins.every((x) => x is String),
  );
  final lock = build ? _toolJson(lockFile) : null;
  if (build)
    _allowed(
      cache != null &&
          lock!['schema'] == 'factory.toolchains.v1' &&
          lock['projects'].length == 2,
    );
  Directory? cacheRoot;
  if (cache != null) {
    final path = p.normalize(cache.absolute.path);
    var ancestor = Directory(path);
    while (_featureType(ancestor.path) == FileSystemEntityType.notFound) {
      _allowed(ancestor.parent.path != ancestor.path);
      ancestor = ancestor.parent;
    }
    final resolved = ancestor.resolveSymbolicLinksSync();
    cacheRoot = Directory(
      p.normalize(p.join(resolved, p.relative(path, from: ancestor.path))),
    );
    _allowed(!roots.any((r) => inside(r, cacheRoot!)));
  }

  final rows = <RowData>[],
      pairs = <(_FlutterInstall, Directory, Map<String, String>)>[];
  for (final (i, root) in roots.indexed) {
    final file = File(p.join(root.path, 'pubspec.yaml'));
    _allowed(
      _featureType(file.path) == FileSystemEntityType.file &&
          _unlinked(file) &&
          file.lengthSync() <= 262144,
    );
    final manifest = file.readAsBytesSync();
    final req = _sdkRequirements(root, utf8.decode(manifest));
    _FlutterInstall? chosen;
    for (final sdk in sdks) {
      if (origins != null && !origins.contains(sdk.lock['origin'])) continue;
      if (lock != null &&
          !const DeepCollectionEquality().equals(
            sdk.lock,
            lock['projects'][i]['sdk'],
          ))
        continue;
      if (req['fvm'] != null && req['fvm'] != sdk.flutter) continue;
      if (!acceptsStable(sdk.lock['dart'], req['dart']) ||
          !acceptsStable(sdk.flutter, req['flutter']))
        continue;
      if (chosen == null ||
          _compareVersion(
                _stableVersion(sdk.flutter),
                _stableVersion(chosen.flutter),
              ) >
              0)
        chosen = sdk;
    }
    _allowed(chosen != null, 'No suitable Flutter and Dart combination');
    rows.add({
      'requirements': req,
      'sdk': chosen!.lock,
      'manifest': _hashBytes(manifest),
    });
    if (cacheRoot != null)
      pairs.add((chosen, root, chosen.environment(root, cacheRoot)));
  }
  final result = <String, dynamic>{
    'schema': 'factory.toolchains.v1',
    'projects': rows,
    if (policy != null)
      'hostPolicy': _digest(lab.canonicalEvidenceJson(policy)),
  };
  if (!build) {
    final parent = Directory(
      lockFile.absolute.parent.resolveSymbolicLinksSync(),
    );
    final target = File(p.join(parent.path, p.basename(lockFile.path)));
    final temp = await parent.createTemp('.factory-lock-');
    try {
      final candidate = File(p.join(temp.path, 'pair.json'));
      await candidate.writeAsString(
        const JsonEncoder.withIndent('  ').convert(result),
        flush: true,
      );
      _moveNew(candidate, target);
    } finally {
      await temp.delete(recursive: true);
    }
    return {
      ...result,
      'pubCaches': [for (final pair in pairs) pair.$3['PUB_CACHE']],
    };
  }
  _allowed(
    const DeepCollectionEquality().equals(lock, result),
    'Lock or manifest changed',
  );
  Future<RowData> run(
    (_FlutterInstall, Directory, Map<String, String>) pair,
  ) async {
    final (sdk, root, env) = pair;
    final watch = Stopwatch()..start();
    var code = 0, step = 'get';
    for (final args in [
      ['pub', 'get', '--offline'],
      ['build', 'web', '--no-pub'],
    ]) {
      step = args.first == 'pub' ? 'get' : 'build';
      try {
        code = await execute(root, [
          sdk.dart,
          sdk.snapshot,
          '--suppress-analytics',
          ...args,
        ], env);
      } on TimeoutException {
        code = 124;
      } on ProcessException {
        code = 126;
      }
      if (code != 0) break;
    }
    return {
      'step': step,
      'code': code,
      'seconds': watch.elapsedMilliseconds / 1000,
      'sdk': sdk.lock,
    };
  }

  final builds = await Future.wait(pairs.map(run));
  final [left, right] = builds;
  return {
    'builds': builds,
    'same_exit': left['code'] == right['code'],
    'same_step': left['step'] == right['step'],
    'both_passed': builds.every((r) => r['step'] == 'build' && r['code'] == 0),
    'seconds_delta':
        ((right['seconds'] - left['seconds']) * 1000).round() / 1000,
  };
}
