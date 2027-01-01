part of '../../factory_server.dart';

const _releaseTools = {
  'releaseGet': ['pub', 'get', '--enforce-lockfile', '--no-example'],
  'packageGet': ['pub', 'get', '--no-example'],
  'packageGetOffline': ['pub', 'get', '--no-example', '--offline'],
  'releaseWeb': ['build', 'web', '--release', '--no-pub'],
  'releaseApk': ['build', 'apk', '--release', '--no-pub'],
  'releaseWindows': ['build', 'windows', '--release', '--no-pub'],
};
const _targets = {
  'web': 'releaseWeb',
  'apk': 'releaseApk',
  'windows': 'releaseWindows',
};
const _maxArtifact = 512 * 1024 * 1024;
final _assetName = RegExp(
  r'^[a-z0-9-]+-v\d+\.\d+\.\d+-(?:web|windows|apk|package)\.(?:zip|apk)$',
);
final _buildId = RegExp(r'^[a-f0-9]{32}$');

String _changelog(List<String> messages) {
  final groups = <String, List<String>>{};
  for (final text in messages) {
    final title = String.fromCharCodes(
      const LineSplitter().convert(text).first.runes.take(240),
    );
    final key = breakingChange.hasMatch(text)
        ? 'Incompatible changes'
        : featureChange.hasMatch(title)
        ? 'Functions'
        : RegExp(r'^fix(?:\([^)]+\))?:').hasMatch(title)
        ? 'Error corrections'
        : 'Other amendments';
    groups.putIfAbsent(key, () => []).add('- $title');
  }
  return String.fromCharCodes(
    groups.entries
        .map((e) => '## ${e.key}\n${e.value.join("\n")}')
        .join('\n\n')
        .runes
        .take(12000),
  );
}

Future<RowData> releasePlan(Dashboard app, String key) async {
  final link = app.links()[key], project = app.board.projects[key];
  _ensure(link != null && project != null, 'missing');
  final root = Directory(link!);
  final row = await app.inspectFlutter(key);
  _ensure(row['changes'] == 0 && row['commit'] != '(initial)', 'dirty');
  final folder = Directory(row['directory']);
  final version = _pubFile(folder, 'pubspec.yaml')['version'];
  _ensure(version is String && stableVersion.hasMatch(version), 'version');
  final head = row['commit'];
  final tags = await _inspectGit(root, [
    'tag',
    '--merged',
    head,
    '--list',
    '--sort=-version:refname',
  ]);
  String stripped(String tag) => tag.replaceFirst(RegExp('^v'), '');
  int compare(String a, String b) {
    List<BigInt> parts(String s) =>
        stripped(s).split('+').first.split('.').map(BigInt.parse).toList();
    final left = parts(a), right = parts(b);
    for (var i = 0; i < 3; i++) {
      final cmp = left[i].compareTo(right[i]);
      if (cmp != 0) return cmp;
    }
    return 0;
  }

  String? base;
  for (final tag in const LineSplitter().convert(tags)) {
    if (!tag.contains('+') &&
        stableVersion.hasMatch(stripped(tag)) &&
        (base == null || compare(tag, base) > 0))
      base = tag;
  }
  final start = base == null
      ? null
      : await _inspectGit(root, [
          'rev-parse',
          '--verify',
          'refs/tags/$base^{commit}',
        ]);
  final log = await _inspectGit(root, [
    'log',
    '--no-merges',
    '--format=%B%x00',
    start == null ? head : '$start..$head',
  ]);
  final messages = log
      .split('\x00')
      .map((m) => m.trim())
      .where((m) => m.isNotEmpty)
      .toList();
  _ensure(messages.isNotEmpty, 'noChanges');
  var suggested = version as String;
  if (base != null) {
    final build = version.contains('+') ? '+${version.split("+").last}' : '';
    final proposed = bumpVersion(stripped(base) + build, messages);
    if (compare(proposed, version) > 0) suggested = proposed;
  }
  final info = <String, dynamic>{
    'key': key,
    'repository': project!['repository'],
    'repositoryId': project['id'],
    'branch': row['branch'],
    'head': head,
    'base': base,
    'start': start,
    'version': version,
    'suggested': suggested,
    'tag': 'v${suggested.split("+").first}',
    'changes': messages.length,
    'notes': _changelog(messages),
    'targets': project['type'] == 'flutter-package'
        ? ['package']
        : [
            for (final target in _targets.keys)
              if ((Platform.isWindows || target != 'windows') &&
                  Directory(
                    p.join(folder.path, target == 'apk' ? 'android' : target),
                  ).existsSync())
                target,
          ],
    'directory': folder.path,
  };
  return {...info, 'fingerprint': _digest(_canonical(info))};
}

Future<void> _releaseVersionChange(
  RowData info,
  Future<void> Function() authorize,
) async {
  _ensure(info['version'] != info['suggested'], 'version');
  final file = File(p.join(info['directory'], 'pubspec.yaml'));
  final raw = await _editable(file), value = utf8.decode(raw);
  final pattern = RegExp(
    "^version:[ \\t]*['\"]?" +
        RegExp.escape(info['version']) +
        r'''['"]?([ \t]*(?:#.*)?\r?)$''',
    multiLine: true,
  );
  _ensure(pattern.allMatches(value).length == 1, 'manifest');
  final text = value.replaceFirstMapped(
    pattern,
    (m) => 'version: ${info["suggested"]}${m[1]}',
  );
  await _replaceChecked(file, raw, utf8.encode(text), authorize);
}

Future<String> _artifactHash(File file) async {
  _ensure(
    file.existsSync() &&
        !FileSystemEntity.isLinkSync(file.path) &&
        file.lengthSync() > 0 &&
        file.lengthSync() <= _maxArtifact,
    'artifact',
  );
  return (await sha256.bind(file.openRead()).first).toString();
}

void _packRelease(
  Directory work,
  String target,
  File out, {
  bool candidate = false,
  bool omitMaps = false,
}) {
  if (target == 'apk') {
    final src = File(
      p.join(
        work.path,
        'build',
        'app',
        'outputs',
        'flutter-apk',
        'app-release.apk',
      ),
    );
    _ensure(
      src.existsSync() &&
          p.equals(src.resolveSymbolicLinksSync(), src.path) &&
          src.lengthSync() <= _maxArtifact,
      'artifact',
    );
    src.copySync(out.path);
    return;
  }
  final folder = switch (target) {
    'web' => Directory(p.join(work.path, 'build', 'web')),
    'windows' => Directory(
      p.join(work.path, 'build', 'windows', 'x64', 'runner', 'Release'),
    ),
    'package' => work,
    _ => throw const CheckFailure('artifact'),
  };
  _ensure(
    folder.existsSync() &&
        p.equals(folder.resolveSymbolicLinksSync(), folder.path),
    'artifact',
  );
  if (target == 'web')
    _ensure(File(p.join(folder.path, 'index.html')).existsSync(), 'artifact');
  if (target == 'windows')
    _ensure(
      folder
          .listSync(followLinks: false)
          .any((e) => e is File && e.path.toLowerCase().endsWith('.exe')),
      'artifact',
    );
  final writer = zipio.ZipFileEncoder()..create(out.path);
  try {
    final entries = folder.listSync(recursive: true, followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entry in entries) {
      final parts = p.split(p.relative(entry.path, from: folder.path));
      if (target == 'package' &&
          ![
            'lib',
            'pubspec.yaml',
            'README.md',
            'CHANGELOG.md',
            'LICENSE',
          ].contains(parts.first))
        continue;
      _ensure(
        entry is! Link &&
            p.equals(entry.resolveSymbolicLinksSync(), entry.path) &&
            parts.every(
              (name) =>
                  !name.contains(r'\') && name != '..' && !name.contains(':'),
            ),
        'artifact',
      );
      if (entry is File) {
        _ensure(
          entry.lengthSync() <= _maxArtifact &&
              out.lengthSync() <= _maxArtifact,
          'artifact',
        );
        if (candidate && parts.last.startsWith(".")) continue;
        if (omitMaps && parts.last.endsWith('.map')) continue;
        writer.addFileSync(entry, parts.join('/'));
      }
    }
  } finally {
    writer.closeSync();
  }
}

final _artifactPackage = RegExp(
  r'^(?:@[a-zA-Z0-9_-]+/)?[a-zA-Z0-9_-][a-zA-Z0-9_.-]*$',
);
final _artifactVersion = RegExp(
  r'^[0-9]+(?:\.[0-9]+){1,3}(?:[-+][0-9a-zA-Z.-]+)?$',
);

Future<RowData> buildArtifactProof(
  RowData job,
  Directory folder,
  String name,
  String checksum,
) async {
  final locks = <String, String>{}, packages = <RowData>[];
  for (final filename in ['pubspec.lock', 'package-lock.json']) {
    final file = File(p.join(folder.path, filename));
    if (!file.existsSync() ||
        FileSystemEntity.isLinkSync(file.path) ||
        file.lengthSync() > 8000000)
      continue;
    final raw = file.readAsBytesSync();
    locks[filename] = sha256.convert(raw).toString();
    final data = filename.endsWith('.json')
        ? jsonDecode(utf8.decode(raw))
        : loadYaml(utf8.decode(raw));
    for (final entry in (data['packages'] as Map).entries) {
      final key = entry.key.split('node_modules/').last,
          version = entry.value['version']?.toString() ?? '';
      if (_artifactPackage.hasMatch(key) &&
          _artifactVersion.hasMatch(version)) {
        packages.add({'package': key, 'version': version, 'lock': filename});
      }
    }
  }
  final tools = Map<String, dynamic>.from(
    (await captureEnvironment(folder))['tools'],
  )..remove('git');
  final reports = <RowData>[];
  for (final step in job['passed']) {
    if (![
      'syncLock',
      'analyze',
      'coverage',
      ..._releaseTools.keys,
    ].contains(step))
      continue;
    final r = {'step': step, 'commit': job['head'], 'result': 'passed'};
    reports.add({...r, 'sha256': _orderHash(r)});
  }
  // A new proof always records the running Dart VM even on mixed hosts.
  tools['dartRuntimeVersion'] = Platform.version.split(' ').first;
  final body = {
    'schema': 'factory.artifact.v2',
    'runtime': 'dart',
    'commit': job['head'],
    'target': job['target'],
    'file': name,
    'sha256': checksum,
    'tools': tools,
    'locks': locks,
    'packages': packages,
    'reports': reports,
    'missing': [
      for (final k in ['frameworkVersion', 'dartSdkVersion'])
        if (!tools.containsKey(k)) k,
      if (packages.isEmpty) 'Parts list',
    ],
  };
  return {...body, 'checksum': _orderHash(body)};
}
