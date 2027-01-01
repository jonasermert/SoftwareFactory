part of '../../factory_server.dart';

bool _excludedInput(String name) => name
    .toLowerCase()
    .split('/')
    .any(
      (part) =>
          part.startsWith('.env') ||
          part.startsWith('secrets.') ||
          const {
            '.dart_tool',
            'build',
            'local.properties',
            'key.properties',
            'google-services.json',
            'googleservice-info.plist',
            '.git',
          }.contains(part) ||
          ['.jks', '.pem', '.key', '.p12', '.keystore'].any(part.endsWith),
    );

Future<Uint8List> _committedBytes(
  Directory root,
  String oid,
  int size,
  Duration remaining,
) async {
  _allowed(RegExp(r'^[0-9a-f]{40}$').hasMatch(oid));
  final tool = _tool(Platform.isWindows ? 'git.exe' : 'git');
  _allowed(tool != null);
  final data = BytesBuilder(copy: false);
  final run = LocalProcesses(
    (_, {required isError}) {},
    onBytes: (bytes, {required isError}) {
      if (isError) return;
      _allowed(data.length + bytes.length <= size);
      data.add(bytes);
    },
    environment: {
      for (final e in checkEnvironment(Platform.environment).entries)
        if (!e.key.toUpperCase().startsWith('GIT_')) e.key: e.value,
      'GIT_OPTIONAL_LOCKS': '0',
      'GIT_TERMINAL_PROMPT': '0',
      'GIT_NO_LAZY_FETCH': '1',
    },
    inherit: false,
  );
  final code = await run.run(
    Command('.', [tool!, '--no-replace-objects', 'cat-file', 'blob', oid]),
    root,
    remaining,
    Cancellation(),
  );
  _allowed(code == 0 && data.length == size);
  return data.takeBytes();
}

Future<RowData> stageWorkerInputs(
  Directory checkout,
  RowData plan,
  Directory destination, {
  required String approved,
  int limit = 16777216,
  int seconds = 60,
  Duration Function()? elapsed,
}) async {
  _allowed(limit >= 1 && limit <= 268435456 && seconds >= 1 && seconds <= 600);
  final review = lab.workerScope(plan);
  _allowed(
    review['ready'] == true && review['sha256'] == approved,
    'unapproved plan',
  );
  final String head = plan['commit'];
  _sha(head);
  final names = <String>{
    for (final item in review['calls'])
      ...(item['files'] as List).cast<String>(),
  }.sorted();
  _allowed(
    names.length <= 1024 && names.every((name) => !_excludedInput(name)),
  );
  final root = Directory(checkout.resolveSymbolicLinksSync());
  final parent = Directory(
    destination.absolute.parent.resolveSymbolicLinksSync(),
  );
  final output = Directory(
    p.join(parent.path, p.basename(destination.absolute.path)),
  );
  _allowed(
    !p.isWithin(root.path, output.path) &&
        _featureType(output.path) == FileSystemEntityType.notFound,
  );
  final num budget = plan['roles'][plan['role']]['timeout'];
  final duration = Duration(
    microseconds: (min(seconds, budget) * 1000000).floor(),
  );
  final clock = Stopwatch()..start();
  Duration remaining() {
    final left = duration - (elapsed?.call() ?? clock.elapsed);
    if (left <= Duration.zero) throw TimeoutException('budget exceeded');
    return left;
  }

  Future<void> checkHead() async {
    _allowed(
      await _inspectGit(root, [
            '--no-replace-objects',
            'rev-parse',
            'HEAD',
          ], timeout: remaining()) ==
          head,
      'revision',
    );
  }

  await checkHead();
  final tree = await _ReportTree.read(root, head, timeout: remaining());
  var total = 0;
  final hashes = <String, String>{};
  final stage = await parent.createTemp('.factory-worker-');
  try {
    _protect(stage.path, 0x1c0);
    for (final name in names) {
      final entry = tree.files[name];
      _allowed(
        entry != null && ['100644', '100755'].contains(entry['mode']),
        'regular files only',
      );
      final int size = entry!['size'];
      total += size;
      _allowed(total <= limit, 'size limit');
      final raw = await _committedBytes(root, entry['oid'], size, remaining());
      final target = File(p.joinAll([stage.path, ...name.split('/')]));
      _allowed(p.isWithin(stage.path, target.path));
      await target.parent.create(recursive: true);
      _allowed(_unlinked(target.parent));
      await target.create(exclusive: true);
      await target.writeAsBytes(raw, flush: true);
      hashes[name] = sha256.convert(raw).toString();
    }
    await checkHead();
    remaining();
    _moveNew(stage, output);
    return {
      'commit': head,
      'files': hashes,
      'bytes': total,
      'network': 'offline',
    };
  } finally {
    if (stage.existsSync()) await stage.delete(recursive: true);
  }
}

Future<RowData> inspectCommittedProject(Directory checkout) async {
  final root = Directory(checkout.resolveSymbolicLinksSync());
  final head = await _inspectGit(root, [
    'rev-parse',
    '--verify',
    'HEAD^{commit}',
  ]);
  final tree = await _ReportTree.read(root, head);
  final files = tree.files.keys
      .where(
        (name) =>
            !_excludedInput(name) &&
            ['100644', '100755'].contains(tree.files[name]!['mode']),
      )
      .sorted();
  final rules = <(String, List<String>)>[];
  for (final path in ['.github/CODEOWNERS', 'CODEOWNERS', 'docs/CODEOWNERS']) {
    if (!files.contains(path)) continue;
    for (final line in const LineSplitter().convert(await tree.blob(path))) {
      final parts = line.split('#').first.trim().split(RegExp(r'\s+'));
      // A matching rule without owners explicitly clears an earlier rule.
      if (parts.first.isNotEmpty)
        rules.add((
          parts.first.replaceFirst(RegExp('^/+'), ''),
          parts.sublist(1),
        ));
    }
    break;
  }
  final packages = <RowData>[];
  for (final path in files.where(
    (s) => p.posix.basename(s) == 'pubspec.yaml',
  )) {
    final name = (await tree.manifest(path))['name'];
    _allowed(name is String && RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name));
    packages.add({
      'package': name,
      'directory': p.posix.dirname(path),
      'owners':
          rules.reversed
              .firstWhereOrNull((r) => lab.matchesOwnerRule(path, r.$1))
              ?.$2 ??
          [],
      'entrypoints': <String>[],
      'analysis': ['dart', 'analyze', '.'],
    });
  }
  final main = RegExp(
    r'^(?:(?:void|Future<void>|FutureOr<void>)\s+)?main\s*\(',
    multiLine: true,
  );
  for (final path in files) {
    if (!path.endsWith('.dart') ||
        ['.g.dart', '.freezed.dart', '_test.dart'].any(path.endsWith))
      continue;
    final candidates = packages.where(
      (m) => m['directory'] == '.' || path.startsWith('${m['directory']}/'),
    );
    if (candidates.isNotEmpty && main.hasMatch(await tree.blob(path))) {
      candidates
          .sortedBy<num>(
            (m) => m['directory'] == '.'
                ? 0
                : (m['directory'] as String).split('/').length,
          )
          .last['entrypoints']
          .add(path);
    }
  }
  const builders = {
    'Makefile',
    'Jenkinsfile',
    'justfile',
    'melos.yaml',
    'build.yaml',
    'fastlane',
    'build.gradle',
    'build.gradle.kts',
    'CMakeLists.txt',
    'Podfile',
  };
  return {
    'commit': head,
    'packages': packages,
    'review': [
      for (final path in files)
        if (builders.contains(p.posix.basename(path)) ||
            path.startsWith('.github/workflows/') ||
            path.split('/').contains('fastlane') ||
            ['.sh', '.bat', '.ps1', '.cmd'].any(path.toLowerCase().endsWith) ||
            tree.files[path]!['mode'] == '100755')
          path,
    ],
    'excluded': tree.files.keys.where(_excludedInput).length,
    'tree': orderHash({
      for (final path in files) path: tree.files[path]!['oid'],
    }),
  };
}

Future<String> newlinePatch(
  Directory checkout,
  String head,
  String name,
) async {
  _allowed(
    RegExp(r'^[a-zA-Z0-9_./-]+\.dart$').hasMatch(name) &&
        !name.startsWith('/') &&
        !name.startsWith('-') &&
        !name.split('/').contains('..') &&
        !_excludedInput(name),
  );
  final root = Directory(checkout.resolveSymbolicLinksSync());
  final tree = await _ReportTree.read(root, head);
  final entry = tree.files[name];
  _allowed(
    entry != null && entry['mode'] == '100644' && entry['size'] <= 262144,
  );
  final data = utf8.decode(
    await _committedBytes(
      root,
      entry!['oid'],
      entry['size'],
      const Duration(seconds: 5),
    ),
  );
  if (data.isEmpty || data.endsWith('\n')) return '';
  final lines = data.split('\n'), n = lines.length;
  return '--- a/$name\n+++ b/$name\n@@ -$n +$n @@\n-${lines.last}\n\\ No newline at end of file\n+${lines.last}\n';
}

Future<RowData> reviewWorkspaces(Directory directory, RowData data) async {
  String relative(String path) {
    _allowed(
      !path.startsWith('/') &&
          !path.contains('\\') &&
          !path.contains(':') &&
          !path.split('/').contains('..'),
    );
    final name = p.posix.normalize(path);
    _allowed(name.isNotEmpty && name != '.');
    return name;
  }

  final root = Directory(directory.resolveSymbolicLinksSync()),
      records = <RowData>[];
  final RowData folders = data['folders'], teams = data['teams'];
  for (final e in folders.entries) {
    final path = Directory(
      p.joinAll([root.path, ...relative(e.key).split('/')]),
    );
    final String owner = e.value['owner'];
    _allowed(path.existsSync() && _unlinked(path) && owner.trim().isNotEmpty);
    final reasons = [if (data['assigned'].contains(e.key)) 'assigned'];
    Future<String> git(List<String> args) =>
        _inspectGit(path, ['--no-replace-objects', ...args]);
    try {
      final top = await git(['rev-parse', '--show-toplevel']);
      _allowed(p.equals(Directory(top).resolveSymbolicLinksSync(), path.path));
      if ((await git([
        'status',
        '--porcelain',
        '--ignored',
        '--untracked-files=normal',
      ])).isNotEmpty)
        reasons.add('local-files');
      if (await git(['rev-parse', 'HEAD']) != e.value['commit'])
        reasons.add('new-commits');
      if ((await git(['stash', 'list'])).isNotEmpty) reasons.add('stash');
      if ((await git(['branch', '--list', '--no-merged', 'HEAD'])).isNotEmpty)
        reasons.add('other-branches');
    } catch (_) {
      reasons.add('unverified');
    }
    records.add({
      'path': e.key,
      'owner': owner,
      'protected': reasons.isNotEmpty,
      'reasons': reasons,
    });
  }
  final rules = {for (final e in teams.entries) relative(e.key): e.value};
  final handoff = <String, List<String>>{};
  for (final value in data['conflicts']) {
    final path = relative(value);
    final matches = rules.keys
        .where((s) => s == path || path.startsWith('$s/'))
        .sortedBy<num>((s) => s.length);
    final String team = matches.isEmpty ? 'unassigned' : rules[matches.last];
    (handoff[team] ??= []).add(value);
  }
  return {'workspaces': records, 'handoff': handoff};
}
