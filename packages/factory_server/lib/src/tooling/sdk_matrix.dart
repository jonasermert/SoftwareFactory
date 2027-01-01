part of '../../factory_server.dart';

String sdkDifference(RowData? first, RowData? second) {
  if (first == null || second == null || first.isEmpty || second.isEmpty)
    return 'SDK missing';
  for (final key in ['resolution', 'analysis', 'tests', 'build']) {
    if (first[key] != second[key]) return key;
    if (first[key] == 'failed') return 'Both failed · $key';
  }
  return first['lock'] == second['lock']
      ? 'Same level of staging'
      : 'Lock file modified';
}

Map<String, List> sdkDelta(RowData a, RowData b) => {
  for (final key in {...a.keys, ...b.keys}.sorted())
    if (a[key] != b[key]) key: [a[key], b[key]],
};
void _validateSdkVersions(List<String> versions) {
  _allowed(
    versions.length == 3 &&
        versions.every(RegExp(r'^[0-9]+(?:\.[0-9]+)*$').hasMatch),
  );
  final minimum = versions.first.split('.').map(int.parse).toList();
  for (final version in versions.skip(1)) {
    final parts = version.split('.').map(int.parse).toList();
    _allowed(
      compareIntSequences(parts, minimum) >= 0,
      'SDK under minimum version',
    );
  }
}

int compareIntSequences(List<int> a, List<int> b) {
  for (int i = 0; i < min(a.length, b.length); i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return a.length.compareTo(b.length);
}

String _sdkEvidenceKey(String head, String member) =>
    member == '.' ? head : '$head:$member';

String _sdkMember(Object? raw) {
  _allowed(raw is String && raw.length <= 240);
  final path = (raw as String).replaceAll('\\', '/');
  _allowed(
    path == '.' ||
        RegExp(r'^[a-zA-Z0-9_./ -]+$').hasMatch(path) &&
            !path.split('/').any(['', '.', '..'].contains),
  );
  return path;
}

/// A workspace member has no local lock. Walk only within the isolated
/// checkout, and never fall back to an unrelated parent of a standalone app.
File sdkLockfile(Directory root, Directory package) {
  var current = package;
  while (true) {
    _allowed(
      p.equals(root.path, current.path) || p.isWithin(root.path, current.path),
    );
    _allowed(
      p.equals(current.resolveSymbolicLinksSync(), current.absolute.path),
    );
    final manifest = File(p.join(current.path, 'pubspec.yaml'));
    _allowed(!FileSystemEntity.isLinkSync(manifest.path));
    if (manifest.existsSync()) {
      final spec = loadYaml(manifest.readAsStringSync());
      if (spec is Map && spec['resolution'] != 'workspace') {
        _allowed(
          p.equals(current.path, package.path) || spec['workspace'] is List,
        );
        final lock = File(p.join(current.path, 'pubspec.lock'));
        _allowed(!FileSystemEntity.isLinkSync(lock.path));
        return lock;
      }
    }
    _allowed(!p.equals(root.path, current.path), 'Workspace root missing');
    current = current.parent;
  }
}

extension _SdkPanel on _OperationsPage {
  Future<List<RowData>> sdkComparison() async {
    final head = app.links().containsKey(project)
        ? await app.checkoutHead(project)
        : null;
    if (head == null) return [_card('No project status', [])];
    final cards = <RowData>[];
    if (operator)
      cards.add(
        _card(
          'SDK-Probe',
          [head],
          actions: [
            _choice('Read the Comparison', 'save', '', {
              'Enter JSON': 'Report of the local CLI',
            }),
          ],
        ),
      );
    if (op == 'save') {
      final row = objectField();
      _allowed(row['commit'] == head);
      final member = _sdkMember(row['directory'] ?? '.');
      _validateSdkVersions([
        row['minimum'],
        row['reference'],
        row['candidate'],
      ]);
      for (final side in ['base', 'target']) {
        _allowed(row.containsKey(side));
        final item = row[side] as RowData?;
        if (item == null) continue;
        _allowed(item.containsKey('resolution'));
        var stopped = false;
        for (final stage in ['resolution', 'analysis', 'tests', 'build']) {
          if (!item.containsKey(stage)) continue;
          _allowed(!stopped, 'Invalid step after failed SDK check');
          stopped = item[stage] == 'failed';
        }
        final packages = item.remove('packages') ?? <String, dynamic>{};
        _allowed(
          packages is RowData &&
              (item['resolution'] != 'failed' ||
                  (packages.isEmpty && item['lock'] == null)) &&
              packages.entries.every(
                (e) =>
                    RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(e.key) &&
                    RegExp(r'^[a-zA-Z0-9.+-]+$').hasMatch(e.value),
              ),
        );
        for (final e in item.entries) {
          _allowed(
            e.key == 'lock'
                ? e.value == null || RegExp(r'^[a-f0-9]{64}$').hasMatch(e.value)
                : [
                        'resolution',
                        'analysis',
                        'tests',
                        'build',
                      ].contains(e.key) &&
                      ['passed', 'failed'].contains(e.value),
          );
        }
        item['packages'] = packages;
      }
      await save(
        'sdk',
        _sdkEvidenceKey(head, member),
        _projectFields(
          {...row, 'directory': member},
          [
            'directory',
            'commit',
            'minimum',
            'reference',
            'candidate',
            'base',
            'target',
          ],
        ),
      );
    }
    for (final row in await all('sdk')) {
      if (row['commit'] != head) continue;
      final changes = sdkDelta(
        row['base']?['packages'] ?? {},
        row['target']?['packages'] ?? {},
      );
      cards.add(
        _report(sdkDifference(row['base'], row['target']), row, [
          'Package changes · ${_literal(changes)}',
          "Directory · ${row['directory'] ?? '.'}",
          for (final k in ['commit', 'minimum', 'reference', 'candidate'])
            '$k · ${row[k]}',
          for (final k in ['base', 'target'])
            "$k · ${_literal({...?row[k] as Map?}..remove('packages'))}",
        ]),
      );
    }
    return cards;
  }
}

bool _sdkTool(File tool) =>
    tool.existsSync() &&
    ['dart', 'flutter'].contains(p.basenameWithoutExtension(tool.path));
Future<String?> installedSdkVersion(File tool) async {
  if (!_sdkTool(tool)) return null;
  final output = StringBuffer();
  final code = await _trialExec(
    tool.absolute.path,
    ['--version'],
    Directory.current,
    60,
    output: output,
  );
  if (code != 0) return null;
  return RegExp(r'(?:Flutter|Dart SDK version:)\s+(\d+\.\d+\.\d+)')
      .firstMatch(output.toString())?[1];
}

Future<void> _cacheCopy(Directory src, Directory dest) async {
  if (!src.existsSync()) return;
  await dest.create(recursive: true);
  await for (final entry in src.list(recursive: true, followLinks: false)) {
    final name = p.join(dest.path, p.relative(entry.path, from: src.path));
    _allowed(p.isWithin(dest.path, name));
    if (entry is Directory) {
      await Directory(name).create(recursive: true);
    } else if (entry is File) {
      await entry.copy(name);
    } else if (entry is Link) {
      throw const FormatException('Linked SDK cache entries are not isolated');
    }
  }
}

Future<RowData?> _probeSdk(
  File tool,
  Directory checkout,
  String head,
  bool build,
  String directory,
) async {
  if (!_sdkTool(tool)) return null;
  final temp = await Directory.systemTemp.createTemp('factory-sdk-');
  try {
    final copy = await _isolatedCopy(checkout, head, temp, 'source');
    _allowed(!p.isAbsolute(directory) && !p.split(directory).contains('..'));
    final package = Directory(p.normalize(p.join(copy.path, directory)));
    _allowed(
      (p.equals(package.path, copy.path) ||
              p.isWithin(copy.path, package.path)) &&
          p.equals(package.resolveSymbolicLinksSync(), package.path),
    );
    final manifest = File(p.join(package.path, 'pubspec.yaml'));
    _allowed(
      manifest.existsSync() && !FileSystemEntity.isLinkSync(manifest.path),
    );
    final cache = Directory(p.join(temp.path, 'cache'));
    final home =
        Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    final original =
        Platform.environment['PUB_CACHE'] ??
        (home == null ? null : p.join(home, '.pub-cache'));
    if (original != null) {
      for (final kind in ['hosted', 'hosted-hashes']) {
        await _cacheCopy(
          Directory(p.join(original, kind)),
          Directory(p.join(cache.path, kind)),
        );
      }
    }
    final flutter = p.basenameWithoutExtension(tool.path) == 'flutter';
    final steps = {
      'resolution': ['pub', 'get', '--offline'],
      'analysis': ['analyze', if (flutter) '--no-pub'],
      'tests': ['test', if (flutter) '--no-pub'],
      if (build && flutter)
        'build': ['build', 'web', '--no-pub', '--no-web-resources-cdn'],
    };
    final result = <String, dynamic>{};
    for (final step in steps.entries) {
      final code = await _trialExec(
        tool.absolute.path,
        step.value,
        package,
        900,
        environment: {'PUB_CACHE': cache.path, 'CI': 'true'},
      );
      result[step.key] = code == 0 ? 'passed' : 'failed';
      if (code != 0) break;
    }
    final lock = result['resolution'] == 'passed'
        ? sdkLockfile(copy, package)
        : null;
    final packages = <String, String>{};
    if (lock != null) {
      _allowed(lock.existsSync(), 'Missing package resolution lock');
      result['lock'] = sha256.convert(lock.readAsBytesSync()).toString();
      final entries = loadYaml(lock.readAsStringSync())['packages'] as Map;
      for (final entry in entries.entries) {
        packages[entry.key] = entry.value['version'].toString();
      }
    } else {
      result['lock'] = null;
    }
    result['packages'] = packages;
    return result;
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<RowData> sdkMatrix(List<String> arguments) async {
  final args = List<String>.of(arguments);
  final index = args.indexOf('--versions');
  _allowed(index >= 0 && args.length >= index + 4);
  final versions = args.sublist(index + 1, index + 4);
  _validateSdkVersions(versions);
  args.removeRange(index, index + 4);
  final options =
      (ArgParser()
            ..addOption('directory', defaultsTo: '.')
            ..addFlag('trusted', negatable: false)
            ..addFlag('preflight', negatable: false)
            ..addFlag('web', negatable: false)
            ..addFlag('parallel', negatable: false))
          .parse(args);
  _allowed(options.flag('trusted') && options.rest.length == 3);
  final root = Directory(
    Directory(options.rest.first).resolveSymbolicLinksSync(),
  );
  final head = await _inspectGit(root, [
    'rev-parse',
    '--verify',
    'HEAD^{commit}',
  ]);
  final tools = [for (final path in options.rest.skip(1)) File(path).absolute];
  _allowed(
    p.basenameWithoutExtension(tools[0].path) ==
        p.basenameWithoutExtension(tools[1].path),
  );
  final member = _sdkMember(options.option('directory'));
  _allowed(
    !options.flag('web') ||
        p.basenameWithoutExtension(tools.first.path) == 'flutter',
    'Flutter required for web builds',
  );
  final actual = [for (final tool in tools) await installedSdkVersion(tool)];
  final expected = versions.sublist(1),
      ready = const ListEquality().equals(actual, versions.sublist(1));
  if (!ready || options.flag('preflight'))
    return {'expected': expected, 'installed': actual, 'ready': ready};
  Future<RowData?> run(File tool) =>
      _probeSdk(tool, root, head, options.flag('web'), member);
  final List<RowData?> results;
  if (options.flag('parallel')) {
    final paths = tools.map((file) => file.resolveSymbolicLinksSync()).toList();
    _allowed(
      !FileSystemEntity.identicalSync(paths.first, paths.last) &&
          !p.equals(p.dirname(paths.first), p.dirname(paths.last)),
    );
    results = await Future.wait(tools.map(run));
  } else {
    results = [for (final tool in tools) await run(tool)];
  }
  return {
    'commit': head,
    'directory': member,
    'minimum': versions[0],
    'reference': versions[1],
    'candidate': versions[2],
    'base': results[0],
    'target': results[1],
  };
}
