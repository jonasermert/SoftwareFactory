part of '../../factory_server.dart';

const _roles = ['app', 'package', 'monorepo', 'windows'];
const _referenceFile = 'path-1.9.1.tar.gz';
const _referenceDigest =
    '75cca69d1490965be98c73ceaea117e8a04dd21217b37b292c9ddbec0d955bc5';

RowData _referenceJson(File file) {
  _evidence(file.lengthSync() <= 65536);
  return decodeUniqueJson(file.readAsStringSync()) as RowData;
}

List<String> referenceGaps(RowData plan) {
  _evidence(_keys(plan, _roles.toSet()));
  bool present(dynamic s) => _candidateLabel(s) && s.trim().runes.length <= 160;
  final seen = {'project': <String>{}, 'owner': <String>{}};
  final gaps = <String>[];
  for (final role in _roles) {
    final item = plan[role] as RowData;
    for (final e in seen.entries) {
      final v = item[e.key];
      if (!present(v)) {
        gaps.add('$role.${e.key} missing');
      } else if (!e.value.add(reports.personKey(v))) {
        gaps.add('$role.${e.key} duplicate');
      }
    }
    if (!['synthetic', 'approved'].contains(item['dataset']))
      gaps.add('$role.dataset unclear');
    if (!present(item['fixture'])) gaps.add('$role.fixture missing');
    if (item['dataset'] == 'approved' && !present(item['approval']))
      gaps.add('$role.approval missing');
  }
  return gaps;
}

Future<RowData> inspectReferenceApp(Directory root, String member) async {
  _evidence(
    member == '.' ||
        RegExp(r'^[a-zA-Z0-9_./ -]+$').hasMatch(member) &&
            !member.split('/').any(['', '.', '..'].contains),
  );
  final head = await _inspectGit(root, [
    'rev-parse',
    '--verify',
    'HEAD^{commit}',
  ]);
  final tree = await _ReportTree.read(root, head);
  final path = member == '.' ? 'pubspec.yaml' : '$member/pubspec.yaml';
  final spec = await tree.manifest(path);
  final name = spec['name'];
  _evidence(
    name is String &&
        RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name) &&
        spec['dependencies']?['flutter']?['sdk'] == 'flutter',
  );
  return {
    'mode': 'local',
    'package': name,
    'directory': member,
    'commit': head,
    'manifest': tree.files[path]!['oid'],
    'release': null,
  };
}

Future<RowData> _verifyReference(
  Directory factory,
  Directory root,
  RowData row,
) async {
  final catalog = parseProjectRegistry(
    File(p.join(factory.path, 'config', 'projects.yaml')).readAsStringSync(),
  );
  final key = row['project'], head = row['commit'];
  _sha(head);
  _evidence(key is String && catalog[key]?['type'] == 'flutter-app');
  final (_, dir) = await DesktopCheckouts._identify(catalog, root, key);
  final inspection = await LocalWorkspace._flutterStatus(key, root, dir);
  return {
    'project': key,
    'expected': head,
    'actual': inspection['commit'],
    'blockers': [
      if (inspection['commit'] != head) 'Deviating Commit',
      if (inspection['changes'] != 0) 'Local changes',
    ],
  };
}

void _verifyArchive(File file) {
  _evidence(
    !FileSystemEntity.isLinkSync(file.path) &&
        file.lengthSync() <= 1048576 &&
        sha256.convert(file.readAsBytesSync()).toString() == _referenceDigest,
  );
}

Future<void> mirrorReference(Directory folder, {required bool offline}) async {
  final target = File(p.join(folder.path, _referenceFile));
  if (offline || target.existsSync()) {
    _verifyArchive(target);
    return;
  }
  folder.createSync(recursive: true);
  final stage = folder.createTempSync('.archive-');
  try {
    final archive = File(p.join(stage.path, _referenceFile));
    final uri = Uri.https('pub.dev', '/api/archives/$_referenceFile');
    await _stageDownloadedArchive(
      archive,
      _downloadArchive(uri, 1048576),
      1048576,
    );
    _verifyArchive(archive);
    _publishNew(archive, target);
  } finally {
    stage.deleteSync(recursive: true);
  }
}

/// GitHub's Flutter monorepo can exceed the normal report tree budget.
/// Inspect just the selected committed blobs, without running any filters.
Future<void> verifyReferenceTree(
  Directory root,
  String role,
  String head,
) async {
  _sha(head);
  _evidence(await _inspectGit(root, ['rev-parse', 'HEAD']) == head);
  Future<String> read(String name) async {
    final record = await _inspectGit(root, [
      '--no-replace-objects',
      'ls-tree',
      '-l',
      head,
      '--',
      name,
    ]);
    _evidence(RegExp(r'^100(?:644|755)\s+blob\s').hasMatch(record));
    final size = int.parse(record.split('\t').first.split(RegExp(r'\s+')).last);
    _evidence(size > 0 && size <= 262144);
    return _inspectGit(root, [
      '--no-replace-objects',
      'cat-file',
      'blob',
      '$head:$name',
    ]);
  }

  Future<Map> manifest(String prefix, String name) async {
    final spec = loadYaml(await read('${prefix}pubspec.yaml'));
    _evidence(spec is Map && spec['name'] == name);
    return spec;
  }

  if (role == 'monorepo') {
    const base = 'packages/url_launcher/url_launcher_',
        interface = 'url_launcher_platform_interface';
    await manifest('${base}platform_interface/', interface);
    for (final platform in ['web', 'windows']) {
      final spec = await manifest('$base$platform/', 'url_launcher_$platform');
      _evidence(
        spec['dependencies'] is Map &&
            spec['dependencies'].containsKey(interface),
      );
    }
  } else {
    _evidence(role == 'windows');
    await manifest('', 'windows_sample');
    _evidence((await read('windows/runner/main.cpp')).contains('wWinMain'));
    await read('lib/main.dart');
  }
}
