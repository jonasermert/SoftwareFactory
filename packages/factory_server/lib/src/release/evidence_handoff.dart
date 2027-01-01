part of '../../factory_server.dart';

Map<String, String> _handoffFiles(RowData plan) {
  final project = plan['project'];
  final before = plan['before'];
  _allowed(
    project is String &&
        project.trim().isNotEmpty &&
        before is num &&
        before.isFinite,
  );
  final entries = <String, String>{};
  for (final RowData row in plan['entries']) {
    _allowed(row.containsKey('project'));
    if (row['project'] != project) continue;
    final finished = row['finished'];
    _allowed(finished is num && finished.isFinite);
    if (finished >= before ||
        row['complete'] != true ||
        row['referenced'] != false ||
        row['approved'] != true)
      continue;
    final String name = row['name'], digest = row['sha256'];
    _allowed(
      RegExp(r'^[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*\.(?:json|txt|md)$')
              .hasMatch(name) &&
          !entries.containsKey(name) &&
          RegExp(r'^[a-f0-9]{64}$').hasMatch(digest),
    );
    entries[name] = digest;
  }
  _allowed(entries.isNotEmpty);
  return entries;
}

bool _regularLocalFile(File file) =>
    _featureType(file.path) == FileSystemEntityType.file &&
    _unlinked(file) &&
    (Platform.isWindows || (file.statSync().mode & 0xf000) == 0x8000);

/// A cache is useful only as a complete substitute for the approved files.
/// Extra files, redirects or a single changed byte invalidate the whole set.
Future<bool> _handoffMatches(
  Directory folder,
  Map<String, String> expected,
) async {
  if (!folder.existsSync() || FileSystemEntity.isLinkSync(folder.path))
    return false;
  final root = Directory(folder.resolveSymbolicLinksSync());
  final actual = <String, String>{};
  await for (final child in root.list(recursive: true, followLinks: false)) {
    if (child is Directory) continue;
    if (child is! File || !_regularLocalFile(child)) return false;
    final path = p.split(p.relative(child.path, from: root.path)).join('/');
    if (!expected.containsKey(path)) return false;
    actual[path] = await _labHash(child);
  }
  return lab.evidenceDifferences(expected, actual).isEmpty;
}

Future<RowData> stageEvidence(
  Directory source,
  RowData plan,
  Directory destination, {
  Directory? cache,
}) async {
  _allowed(source.existsSync() && !FileSystemEntity.isLinkSync(source.path));
  final root = Directory(source.resolveSymbolicLinksSync());
  final parent = Directory(
    destination.absolute.parent.resolveSymbolicLinksSync(),
  );
  final target = Directory(
    p.join(parent.path, p.basename(destination.absolute.path)),
  );
  _allowed(
    !p.isWithin(root.path, target.path) &&
        _featureType(target.path) == FileSystemEntityType.notFound,
  );
  final files = _handoffFiles(plan);
  var hit = false;
  if (cache != null) {
    try {
      hit = await _handoffMatches(cache, files);
    } on FileSystemException {
      hit = false;
    }
  }
  final from = hit ? Directory(cache!.resolveSymbolicLinksSync()) : root;
  final temp = await parent.createTemp('.factory-evidence-');
  try {
    final folder = Directory(p.join(temp.path, 'bundle'));
    final data = Directory(p.join(folder.path, 'data'));
    await _privateDirectory(folder);
    await _privateDirectory(data);
    for (final entry in files.entries) {
      final name = p.joinAll(p.posix.split(entry.key));
      final file = File(p.join(from.path, name));
      _allowed(_regularLocalFile(file));
      final copy = File(p.join(data.path, name));
      await _privateDirectory(copy.parent);
      await copy.create(exclusive: true);
      _protect(copy.path, 0x180);
      await file.openRead().pipe(copy.openWrite());
      _allowed(await _labHash(copy) == entry.value, 'Mismatched evidence');
    }
    _allowed(await _handoffMatches(data, files));
    final result = <String, dynamic>{
      'project': plan['project'],
      'files': files,
      'cacheHit': hit,
    };
    final manifest = File(p.join(folder.path, 'manifest.json'))
      ..createSync(exclusive: true);
    _protect(manifest.path, 0x180);
    await manifest.writeAsString(
      lab.canonicalEvidenceJson(result),
      flush: true,
    );
    _moveNew(folder, target);
    return result;
  } finally {
    await temp.delete(recursive: true);
  }
}
