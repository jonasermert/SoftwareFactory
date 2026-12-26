part of '../factory_server.dart';

Future<String> _candidateCommit(Directory root) async {
  _verify(
    (await _inspectGit(root, [
      'status',
      '--porcelain',
      '--untracked-files=normal',
    ])).isEmpty,
    'Use clean checkout',
  );
  final head = await _inspectGit(root, [
    'rev-parse',
    '--verify',
    'HEAD^{commit}',
  ]);
  _verify(RegExp(r'^[0-9a-f]{40}$').hasMatch(head), 'Invalid commit');
  return head;
}

Directory _candidateOutput(Directory root, Directory path) {
  final target = Directory(p.normalize(path.absolute.path));
  // Check each existing ancestor before creating any missing parents.
  var existing = target.parent;
  while (_featureType(existing.path) == FileSystemEntityType.notFound &&
      !p.equals(existing.path, existing.parent.path)) {
    existing = existing.parent;
  }
  _verify(existing.existsSync(), 'Missing destination volume');
  final dest = Directory(
    p.join(
      existing.resolveSymbolicLinksSync(),
      p.relative(target.path, from: existing.path),
    ),
  );
  _verify(
    !p.equals(root.path, dest.path) &&
        !p.isWithin(root.path, dest.path) &&
        !p.equals(root.path, target.path) &&
        !p.isWithin(root.path, target.path),
    'Select output outside of the checkout',
  );
  _verify(
    _featureType(dest.path) == FileSystemEntityType.notFound,
    'Specify new output folders',
  );
  return dest;
}

/// Stage the candidate beside the requested destination. The build callback
/// runs in the operator process only, never on a dashboard request.
Future<void> buildLocalCandidate(
  Directory checkout,
  Directory output, {
  required String binaryName,
  required String platform,
  bool flutterWeb = false,
  required Future<void> Function(Directory temp, File binary, String version)
  build,
}) async {
  final root = Directory(checkout.resolveSymbolicLinksSync());
  final dest = _candidateOutput(root, output);
  _verify(
    RegExp(r'^factory-[a-z0-9]+-[A-Za-z0-9_]+$').hasMatch(binaryName),
    'Invalid CLI filename',
  );
  final head = await _candidateCommit(root);
  final source = File(p.join(root.path, 'VERSION'));
  _verify(_regularLocalFile(source), 'Invalid version file');
  final version = source.readAsStringSync().trim();
  _verify(
    RegExp(r'^\d+\.\d+\.\d+(?:-[a-zA-Z0-9.-]+)?(?:\+[a-zA-Z0-9.-]+)?$')
        .hasMatch(version),
    'Invalid version',
  );
  final dashboard = Directory(p.join(root.path, 'apps', 'factory_dashboard'));
  for (final pkg in [
    dashboard,
    Directory(p.join(root.path, 'packages', 'factory_cli')),
  ]) {
    _verify(
      _pubFile(pkg, 'pubspec.yaml')['version'] == version,
      'Different version in ${p.basename(pkg.path)}',
    );
  }
  final release = File(p.join(root.path, 'docs', 'releases', '$version.md'));
  _verify(_regularLocalFile(release), 'Missing release notes');
  dest.parent.createSync(recursive: true);
  _verify(_unlinked(dest.parent), 'Linked output');
  final temp = await dest.parent.createTemp('.factory-candidate-');
  try {
    final stage = Directory(p.join(temp.path, 'bundle'));
    await _privateDirectory(stage);
    File file(String name) => File(p.join(stage.path, name));
    final executable = File(
      p.join(temp.path, Platform.isWindows ? '$binaryName.exe' : binaryName),
    );
    await build(temp, executable, version);
    _verify(
      _regularLocalFile(executable) &&
          _regularLocalFile(release) &&
          _unlinked(stage) &&
          _unlinked(temp),
      'Linked build artifact',
    );
    executable.renameSync(file(binaryName).path);
    if (flutterWeb) {
      // Only package this run's private output, never a previous Vite build.
      final web = Directory(p.join(temp.path, 'build', 'web'));
      _verify(_unlinked(web), 'Linked web build');
      final metadata = await webManifest(web, head, version);
      (metadata['hashes'] as Map).removeWhere(
        (name, _) => name.endsWith('.map'),
      );
      final versionFile = File(p.join(web.path, 'version.json'));
      // Replace the directory entry instead of following a hard link.
      versionFile.deleteSync();
      versionFile.createSync(exclusive: true);
      versionFile.writeAsStringSync(jsonEncode(metadata));
    }
    _packRelease(
      flutterWeb ? temp : dashboard,
      'web',
      file('dashboard-$version.zip'),
      candidate: true,
      omitMaps: flutterWeb,
    );
    release.copySync(file('RELEASE.md').path);
    file('manifest.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'version': version,
        'head': head,
        'platform': platform,
        'binary': binaryName,
        'status': 'candidate',
        if (flutterWeb) 'schema': 'factory.candidate.v2',
      }),
    );
    final sums = StringBuffer();
    for (final entry
        in stage.listSync(followLinks: false).sortedBy((e) => e.path)) {
      _verify(
        entry is File && _regularLocalFile(entry),
        'Unexpected package file',
      );
      sums.writeln(
        '${await _labHash(entry as File)}  ${p.basename(entry.path)}',
      );
    }
    file('SHA256SUMS').writeAsStringSync(sums.toString());
    await inspectBundle(stage, head, version);
    _verify(
      head == await _candidateCommit(root),
      'Checkout has changed in construction',
    );
    _verify(_unlinked(dest.parent) && _unlinked(stage), 'Linked output');
    _moveNew(stage, dest);
  } finally {
    if (temp.existsSync() && _unlinked(temp))
      await temp.delete(recursive: true);
  }
}
