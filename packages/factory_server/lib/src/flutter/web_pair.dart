part of '../../factory_server.dart';

/// Builds run with the current user's permissions. Only call this entry point
/// from the trusted SDK command, never from a dashboard or a task payload.
Future<RowData> buildWebPair(
  Directory checkout,
  Directory output,
  File flutter, {
  String base = '/',
  bool profile = false,
  Future<int> Function(String, List<String>, Directory, int) run = _trialExec,
}) async {
  _allowed(RegExp(r'^/(?:[a-zA-Z0-9_-]+/)*$').hasMatch(base));
  final source = Directory(checkout.resolveSymbolicLinksSync());
  final parent = Directory(output.absolute.parent.resolveSymbolicLinksSync());
  final dest = Directory(p.join(parent.path, p.basename(output.absolute.path)));
  _allowed(
    !p.equals(source.path, dest.path) &&
        !p.isWithin(source.path, dest.path) &&
        _featureType(dest.path) == FileSystemEntityType.notFound,
    'New external output folder required',
  );
  final commit = await _inspectGit(source, ['rev-parse', 'HEAD']);
  _sha(commit);
  final targets = <String, dynamic>{};
  final result = <String, dynamic>{
    'commit': commit,
    'base': base,
    'profile': profile,
    'targets': targets,
  };
  final temp = await parent.createTemp('.factory-web-pair-');
  try {
    final stage = await Directory(p.join(temp.path, 'artifacts')).create();
    for (final target in ['js', 'wasm']) {
      final clone = await _isolatedCopy(
        source,
        commit,
        temp,
        'checkout-$target',
      );
      final folder = Directory(p.join(clone.path, 'build', 'web'));
      _allowed(
        _featureType(folder.parent.path) != FileSystemEntityType.link &&
            _featureType(folder.path) == FileSystemEntityType.notFound,
        'Committed build output',
      );
      final args = [
        'build',
        'web',
        profile ? '--profile' : '--release',
        '--no-pub',
        '--base-href',
        base,
        if (target == 'wasm') '--wasm',
      ];
      for (final step in [
        ['pub', 'get', '--offline'],
        args,
      ]) {
        _allowed(
          await run(flutter.path, step, clone, 1200) == 0,
          'Flutter build failed',
        );
      }
      _allowed(
        _unlinked(folder) && folder.resolveSymbolicLinksSync() == folder.path,
        'Linked build',
      );
      final snapshot = WebSnapshot(folder);
      _allowed(
        snapshot._files['main.dart.$target']?.isNotEmpty == true,
        'Missing entry point',
      );
      for (final entry in snapshot._files.entries) {
        final asset = File(p.join(stage.path, target, entry.key));
        await asset.parent.create(recursive: true);
        await asset.create(exclusive: true);
        await asset.writeAsBytes(entry.value, flush: true);
      }
      final expected = snapshot.manifest;
      final written = WebSnapshot(Directory(p.join(stage.path, target)));
      _allowed(
        const MapEquality<String, String>().equals(expected, written.manifest),
      );
      targets[target] = {
        'args': ['flutter', ...args],
        'files': expected,
      };
    }
    await File(p.join(stage.path, 'manifest.json'))
        .writeAsString(_prettyJSON.convert(result), flush: true);
    _moveNew(stage, dest);
    return result;
  } finally {
    await temp.delete(recursive: true);
  }
}
