part of '../../factory_server.dart';

String get _labHost => Platform.isMacOS
    ? 'Darwin'
    : Platform.isWindows
    ? 'Windows'
    : Platform.isLinux
    ? 'Linux'
    : Platform.operatingSystem;

final _labTargets = {
  'checks': <String>[],
  'web': ['build', 'web', '--release', '--no-pub'],
  'wasm': ['build', 'web', '--release', '--wasm', '--no-pub'],
  for (final item in ['linux', 'macos', 'windows'])
    item: ['build', item, '--release', '--no-pub'],
  'ios': [
    'build',
    'ios',
    '--simulator',
    '--debug',
    '--no-codesign',
    '--no-pub',
  ],
  'apk': ['build', 'apk', '--debug', '--no-pub'],
};

List<List<String>> flutterLabPlan(String target, [String? device]) {
  final host = const {
    'linux': 'Linux',
    'macos': 'Darwin',
    'windows': 'Windows',
    'ios': 'Darwin',
  }[target];
  _allowed(
    _labTargets.containsKey(target) && (host == null || host == _labHost),
    'Host or target',
  );
  if (device != null)
    _allowed(
      RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._:-]{0,100}$').hasMatch(device),
      'Device identification',
    );
  return [
    ['--version', '--machine'],
    ['pub', 'get', '--offline'],
    ['analyze', '--no-pub'],
    ['test', '--no-pub', '--coverage'],
    if (device != null) ['test', 'integration_test', '--no-pub', '-d', device],
    if (target != 'checks') _labTargets[target]!,
  ];
}

Future<String> _labHash(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();

Future<RowData> _labCommand(
  File sdk,
  List<String> args,
  Directory cwd,
  int seconds,
) async {
  final watch = Stopwatch()..start(),
      log = _FileDigest(),
      hash = sha256.startChunkedConversion(log);
  final metadata = BytesBuilder();
  int? code;
  try {
    code = await _trialExec(
      sdk.path,
      args,
      cwd,
      seconds,
      onBytes: (chunk, {required isError}) {
        hash.add(chunk);
        if (args.first == '--version' && metadata.length <= 65536) {
          metadata.add(chunk.take(65537 - metadata.length).toList());
        }
      },
    );
  } on TimeoutException {
    // Preserve the digest of the bytes received before process termination.
  } finally {
    hash.close();
  }
  final version = <String, String>{};
  if (code == 0 && args.first == '--version') {
    _allowed(metadata.length <= 65536);
    final data = decodeUniqueJson(utf8.decode(metadata.takeBytes()));
    for (final key in [
      'frameworkVersion',
      'frameworkRevision',
      'dartSdkVersion',
    ]) {
      _allowed(data is Map && data[key] is String, 'Incomplete SDK version');
      version[key] = data[key] as String;
    }
  }
  return {
    'args': args,
    'exit': code,
    'timedOut': code == null,
    'seconds': watch.elapsedMilliseconds / 1000,
    'sdk': version,
    'logSha256': log.value.toString(),
  };
}

void _labPath(Directory root, FileSystemEntity file) {
  _allowed(
    !FileSystemEntity.isLinkSync(file.path) &&
        p.equals(file.path, file.resolveSymbolicLinksSync()) &&
        p.isWithin(root.path, file.path),
    'Linked output',
  );
}

Future<RowData> flutterLabArtifacts(Directory folder, String target) async {
  _allowed(_labTargets.containsKey(target));
  final root = Directory(folder.resolveSymbolicLinksSync());
  final paths = <File>[];
  if (target == 'checks' || target == 'apk') {
    paths.add(
      File(
        p.join(
          root.path,
          target == 'checks'
              ? 'coverage/lcov.info'
              : 'build/app/outputs/flutter-apk/app-debug.apk',
        ),
      ),
    );
  } else {
    final path = Directory(
      p.join(root.path, 'build', target == 'wasm' ? 'web' : target),
    );
    _allowed(path.existsSync(), 'Output missing');
    _labPath(root, path);
    await for (final entry in path.list(recursive: true, followLinks: false)) {
      _allowed(entry is! Link, 'Linked output');
      if (entry is File) paths.add(entry);
    }
  }
  final found = <String, dynamic>{};
  for (final file in paths) {
    _allowed(file.existsSync(), 'Output missing');
    _labPath(root, file);
    final name = p.split(p.relative(file.path, from: root.path)).join('/');
    found[name] = {
      'sha256': await _labHash(file),
      'bytes': await file.length(),
    };
  }
  _allowed(
    found.isNotEmpty &&
        switch (target) {
          'web' || 'wasm' => [
            'index.html',
            'flutter_bootstrap.js',
            target == 'web' ? 'main.dart.js' : 'main.dart.wasm',
          ].every((name) => found.containsKey('build/web/$name')),
          'windows' => found.keys.any(
            (name) =>
                name.endsWith('.exe') && name.contains('/runner/Release/'),
          ),
          'ios' || 'macos' => found.keys.any(
            (name) => name.contains('.app/') && name.endsWith('Info.plist'),
          ),
          'linux' => found.keys.any(
            (name) =>
                name.contains('/bundle/') && name.endsWith('/data/icudtl.dat'),
          ),
          _ => true,
        },
    'Incomplete output',
  );
  return found;
}

/// Deliberately CLI-only. A detached working copy separates build products,
/// but a Flutter build can execute arbitrary code with the caller's rights.
Future<RowData> runFlutterLab(List<String> args) async {
  _allowed(args.length >= 4 && args.last == '--trusted');
  final options =
      (ArgParser()
            ..addOption(
              'target',
              allowed: _labTargets.keys,
              defaultsTo: 'checks',
            )
            ..addOption('timeout', defaultsTo: '600')
            ..addOption('package', defaultsTo: '.')
            ..addOption('integration')
            ..addMultiOption('patch', splitCommas: false))
          .parse(args.sublist(3, args.length - 1));
  final target = options.option('target')!,
      secs = int.parse(options.option('timeout')!);
  final plan = flutterLabPlan(target, options.option('integration'));
  final package = options.option('package')!.replaceAll('\\', '/');
  _allowed(
    options.rest.isEmpty &&
        secs >= 1 &&
        secs <= 3600 &&
        package.isNotEmpty &&
        !package.contains(':') &&
        !package.startsWith('/') &&
        !package.split('/').contains('..'),
  );
  final source = Directory(Directory(args.first).resolveSymbolicLinksSync());
  final sdk = File(File(args[2]).resolveSymbolicLinksSync());
  final patches = options.multiOption('patch').map(File.new).toList();
  final steps = <RowData>[];
  final report = <String, dynamic>{
    'commit': args[1],
    'target': target,
    'package': p.posix.normalize(package),
    'host': _labHost,
    'launcherSha256': await _labHash(sdk),
    if (patches.isNotEmpty)
      'patches': [for (final file in patches) await _labHash(file)],
    'steps': steps,
    'passed': false,
  };
  final temp = await Directory.systemTemp.createTemp('factory-checkout-');
  try {
    final clone = await _isolatedCopy(
      source,
      args[1],
      temp,
      'repo',
      historical: true,
      patches: patches,
    );
    await for (final entry in clone.list(recursive: true, followLinks: false)) {
      _allowed(entry is! Link, 'Linked checkout');
      if (entry is Directory) _labPath(clone, entry);
    }
    final cwd = Directory(
      Directory(p.join(clone.path, package)).resolveSymbolicLinksSync(),
    );
    _allowed(
      (p.equals(cwd.path, clone.path) || p.isWithin(clone.path, cwd.path)) &&
          File(p.join(cwd.path, 'pubspec.yaml')).existsSync(),
      'Package missing',
    );
    for (final name in ['build', 'coverage', '.dart_tool']) {
      _allowed(
        FileSystemEntity.typeSync(p.join(cwd.path, name), followLinks: false) ==
            FileSystemEntityType.notFound,
        'Versioned output directory',
      );
    }
    for (final command in plan) {
      final step = await _labCommand(sdk, command, cwd, secs);
      steps.add(step);
      if (step['exit'] != 0) return report;
    }
    final lock = File(p.join(cwd.path, 'pubspec.lock'));
    if (lock.existsSync() && !FileSystemEntity.isLinkSync(lock.path))
      report['lockSha256'] = await _labHash(lock);
    report['artifacts'] = await flutterLabArtifacts(cwd, target);
    report['passed'] = true;
    return report;
  } finally {
    await temp.delete(recursive: true);
  }
}
