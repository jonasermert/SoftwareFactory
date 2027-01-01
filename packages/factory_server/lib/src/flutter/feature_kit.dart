part of '../../factory_server.dart';

FileSystemEntityType _featureType(String path) =>
    FileSystemEntity.typeSync(path, followLinks: false);

String _featureText(File file, [int maxBytes = 4194304]) {
  _allowed(
    _featureType(file.path) == FileSystemEntityType.file &&
        _unlinked(file) &&
        file.lengthSync() <= maxBytes,
  );
  return file.readAsStringSync();
}

Directory _featureFolder(Directory root, String name, {bool create = false}) {
  final path = name.replaceAll('\\', '/');
  _allowed(
    path.isNotEmpty &&
        !path.startsWith('/') &&
        !path.contains(':') &&
        !path.split('/').contains('..'),
  );
  var dir = root;
  for (final segment in path.split('/')) {
    if (segment == '.' || segment.isEmpty) continue;
    dir = Directory(p.join(dir.path, segment));
    if (_featureType(dir.path) == FileSystemEntityType.notFound) {
      if (!create) continue;
      dir.createSync();
    }
    _allowed(
      dir.existsSync() && _unlinked(dir),
      'Linked or invalid package directory',
    );
  }
  return dir;
}

List<String> _featureKeyConflicts(Directory root, Map<String, String> plan) {
  final proposed = plan.keys.singleWhere((name) => name.endsWith('/keys.json'));
  final keys = (jsonDecode(plan[proposed]!) as List).cast<String>().toSet();
  var arb = 'lib/l10n';
  final config = File(p.join(root.path, 'l10n.yaml'));
  if (_featureType(config.path) != FileSystemEntityType.notFound) {
    final options = loadYaml(_featureText(config)) ?? {};
    _allowed(options is Map);
    if (options.containsKey('arb-dir')) {
      _allowed(options['arb-dir'] is String);
      arb = options['arb-dir'];
    }
  }
  final conflicts = <String>[];
  for (final proposals in [false, true]) {
    final folder = _featureFolder(root, proposals ? 'factory/proposals' : arb);
    if (!folder.existsSync()) continue;
    final candidates = <File>[];
    for (final item in folder.listSync(followLinks: false)) {
      if (proposals) {
        _allowed(item is! Link);
        if (item is! Directory) continue;
        _allowed(_unlinked(item));
        final file = File(p.join(item.path, 'keys.json'));
        if (_featureType(file.path) != FileSystemEntityType.notFound)
          candidates.add(file);
      } else if (item.path.endsWith('.arb')) {
        _allowed(item is File);
        candidates.add(item as File);
      }
    }
    for (final file in candidates.sortedBy((item) => item.path)) {
      final rel = p.split(p.relative(file.path, from: root.path)).join('/');
      if (rel == proposed) continue;
      final data = decodeUniqueJson(_featureText(file));
      _allowed(
        proposals
            ? data is List && data.every((v) => v is String)
            : data is Map,
        'Language format',
      );
      final Iterable names = proposals ? data : data.keys;
      if (names.any(keys.contains)) conflicts.add(rel);
    }
  }
  return conflicts;
}

/// A preview is read-only. Complete the conflict scan before publishing even
/// the first file. Never replace a file in the user's working tree.
Future<RowData> generateFeature(
  Directory project,
  String term, {
  String profile = 'feature',
  bool apply = false,
}) async {
  final root = Directory(project.resolveSymbolicLinksSync());
  final manifest = loadYaml(
    _featureText(File(p.join(root.path, 'pubspec.yaml')), 262144),
  );
  _allowed(manifest is Map && manifest['name'] is String);
  final plan = reports.featureFiles(manifest['name'], term, profile);
  final pending = <String>[], conflicts = <String>[], written = <String>[];
  for (final entry in plan.entries) {
    switch (await _fileChange(root, entry.key, utf8.encode(entry.value))) {
      case 'new':
        pending.add(entry.key);
      case 'identical':
        break;
      default:
        conflicts.add(entry.key);
    }
  }
  if (conflicts.isEmpty) conflicts.addAll(_featureKeyConflicts(root, plan));
  if (apply && conflicts.isEmpty && pending.isNotEmpty) {
    final stage = await root.createTemp('.factory-feature-');
    try {
      for (final name in pending) {
        final file = File(p.join(stage.path, name));
        await file.create(recursive: true, exclusive: true);
        await file.writeAsString(plan[name]!);
      }
      for (final name in pending) {
        _featureFolder(root, p.posix.dirname(name), create: true);
        _moveNew(File(p.join(stage.path, name)), File(p.join(root.path, name)));
        written.add(name);
      }
    } finally {
      await stage.delete(recursive: true);
    }
  }
  return {'pending': pending, 'conflicts': conflicts, 'written': written};
}

Future<RowData> featurePatch(
  Directory project,
  String term,
  int issue,
  Directory destination, {
  RowData? edits,
}) async {
  _allowed(issue > 0);
  final root = Directory(project.resolveSymbolicLinksSync());
  final dest = p.normalize(destination.absolute.path);
  final parent = Directory(
    Directory(p.dirname(dest)).resolveSymbolicLinksSync(),
  );
  final output = Directory(p.join(parent.path, p.basename(dest)));
  _allowed(
    !p.isWithin(root.path, output.path) &&
        _featureType(output.path) == FileSystemEntityType.notFound,
  );
  final watch = Stopwatch()..start();
  final head = await _inspectGit(root, ['rev-parse', 'HEAD']);
  final temp = await parent.createTemp('.factory-patch-');
  try {
    final stage = Directory(p.join(temp.path, 'preview'))..createSync();
    final patch = File(p.join(stage.path, 'feature.patch'));
    final candidate = await _isolatedCopy(root, head, temp, 'candidate');
    final result = await generateFeature(candidate, term, apply: true);
    final files = result['written'] as List<String>;
    _allowed(files.isNotEmpty && result['conflicts'].isEmpty);
    if (edits != null) {
      for (final e in edits.entries) {
        _allowed(
          files.contains(e.key) &&
              e.key.endsWith('.dart') &&
              e.value is String &&
              e.value.trim().isNotEmpty,
        );
        await File(p.join(candidate.path, e.key)).writeAsString(e.value);
      }
    }
    Future<void> git(Directory cwd, List<String> args) async {
      final code = await _trialExec(
        _tool(Platform.isWindows ? 'git.exe' : 'git')!,
        [
          '-c',
          'core.hooksPath=${p.join(temp.path, 'no-hooks')}',
          '-c',
          'core.fsmonitor=false',
          '-c',
          'core.autocrlf=false',
          ...args,
        ],
        cwd,
        60,
        environment: {
          'GIT_CONFIG_NOSYSTEM': '1',
          'GIT_CONFIG_GLOBAL': Platform.isWindows ? 'NUL' : '/dev/null',
          'GIT_TERMINAL_PROMPT': '0',
        },
      );
      _allowed(code == 0);
    }

    await git(candidate, ['add', '--', ...files]);
    await git(candidate, [
      'diff',
      '--cached',
      '--binary',
      '--no-ext-diff',
      '--no-textconv',
      '--output=${patch.path}',
      'HEAD',
      '--',
      ...files,
    ]);
    final tree = await _inspectGit(candidate, ['write-tree']);
    final verify = await _isolatedCopy(root, head, temp, 'verify');
    await git(verify, ['apply', '--index', '--', patch.path]);
    _allowed(
      await _inspectGit(verify, ['write-tree']) == tree,
      'Patch tree drift',
    );
    await git(verify, ['apply', '--reverse', '--index', '--', patch.path]);
    _allowed(
      await _inspectGit(verify, ['write-tree']) ==
              await _inspectGit(verify, ['rev-parse', 'HEAD^{tree}']) &&
          (await _inspectGit(verify, ['status', '--porcelain'])).isEmpty,
      'Incomplete rollback',
    );
    final report = <String, dynamic>{
      'issue': issue,
      'base': head,
      'tree': tree,
      'files': files.sorted(),
      'rollback': true,
      'patchSha256': await _labHash(patch),
      'durationMs': watch.elapsedMilliseconds,
    };
    await File(p.join(stage.path, 'report.json'))
        .writeAsString(_prettyJSON.convert(report));
    _moveNew(stage, output);
    return report;
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<RowData> inspectPatchCost(Directory folder, RowData observations) async {
  final root = Directory(folder.resolveSymbolicLinksSync());
  final plan = decodeUniqueJson(
    _featureText(File(p.join(root.path, 'report.json'))),
  ) as RowData;
  final patch = File(p.join(root.path, 'feature.patch'));
  _allowed(
    _featureType(patch.path) == FileSystemEntityType.file && _unlinked(patch),
  );
  return reports.patchCost(plan, observations, await _labHash(patch));
}
