part of '../../factory_server.dart';

String _configuration(Directory root) {
  final bytes = <int>[];
  // The project CLI may keep its own settings next to the manifest.
  final settings = [
    for (final entity in root.listSync(followLinks: false))
      if (RegExp(r'^\.[a-z0-9_-]+\.yaml$').hasMatch(p.basename(entity.path)))
        p.basename(entity.path),
  ]..sort();
  for (final name in ['pubspec.yaml', 'pubspec.lock', ...settings]) {
    final file = File(p.join(root.path, name));
    _validCli(!FileSystemEntity.isLinkSync(file.path), 'Linked configuration.');
    if (file.existsSync()) {
      _validCli(file.lengthSync() <= 4000000);
      bytes
        ..addAll(utf8.encode(name))
        ..addAll(sha256.convert(file.readAsBytesSync()).bytes);
    }
  }
  return sha256.convert(bytes).toString();
}

void _publishNew(File source, File target) {
  try {
    publishNewFile(source, target);
  } on FileSystemException {
    throw Denied(400, 'Invalid terminal request.');
  }
}

class _CliPreview {
  _CliPreview(this.root, this.head) : stamp = _configuration(root);
  final Directory root;
  final String head, stamp;
  final files = <String, List<int>>{};

  File _target(String name) {
    _validCli(
      RegExp(r'^(?:lib|test)/(?:[a-zA-Z0-9_]+/)*[a-zA-Z0-9_]+\.dart$')
          .hasMatch(name),
      'Only new dart files allowed under lib or test.',
    );
    var path = root.path;
    for (final part in name.split('/')) {
      _validCli(
        !RegExp(
          r'^(?:con|prn|aux|nul|com\d|lpt\d)(?:\.dart)?$',
          caseSensitive: false,
        ).hasMatch(part),
      );
      path = p.join(path, part);
      _validCli(
        !FileSystemEntity.isLinkSync(path),
        'File existing or linked · $name',
      );
    }
    _validCli(
      FileSystemEntity.typeSync(path, followLinks: false) ==
          FileSystemEntityType.notFound,
      'File existing or linked · $name',
    );
    return File(path);
  }

  String collect(Directory stage, {required bool includeNotes}) {
    final lines = ['', 'Preview · No changes in the checkout yet'];
    var size = 0;
    final entries = stage.listSync(followLinks: false, recursive: true)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entries) {
      _validCli(entity is! Link, 'Linked output.');
      if (entity is Directory) continue;
      final name = p.split(p.relative(entity.path, from: stage.path)).join('/');
      if (name == 'pubspec.yaml') continue;
      _target(name);
      _validCli(entity is File && files.length < 32);
      size += (entity as File).lengthSync();
      _validCli(size <= 24000, 'Preview too big.');
      final bytes = entity.readAsBytesSync();
      lines.addAll(['+ $name', utf8.decode(bytes)]);
      files[name] = bytes;
    }
    _validCli(files.isNotEmpty, 'No new Dart files.');
    if (includeNotes) {
      lines.add('Factory proposal · requires package:test as a dev dependency');
      for (final file in _notesFiles.entries) {
        final name = file.key;
        _target(name);
        _validCli(
          !files.containsKey(name),
          'Duplicate generator output · $name',
        );
        final bytes = utf8.encode(file.value);
        size += bytes.length;
        _validCli(files.length < 32 && size <= 24000, 'Preview too big.');
        files[name] = bytes;
        lines.addAll(['+ $name', file.value]);
      }
    }
    final summary = lines.join('\n');
    final clean = StringBuffer();
    CliOutput(clean.write)
      ..add(summary)
      ..finish();
    _validCli(
      clean.toString() == summary,
      'Preview may contain confidential values.',
    );
    return summary;
  }

  void apply(Directory folder, String commit) {
    _validCli(
      files.isNotEmpty &&
          folder.path == root.path &&
          commit == head &&
          stamp == _configuration(root),
      'Working copy or release modified. Renew the preview.',
    );
    for (final name in files.keys) {
      _target(name);
    }
    final staged = root.createTempSync('.factory-cli-');
    final written = <(File, File)>[];
    final created = <Directory>[];
    try {
      for (final entry in files.entries) {
        final target = _target(entry.key);
        var parent = root;
        for (final part in entry.key.split('/')..removeLast()) {
          parent = Directory(p.join(parent.path, part));
          if (!parent.existsSync()) {
            parent.createSync();
            created.add(parent);
          }
        }
        final source = File(p.join(staged.path, '${written.length}'))
          ..writeAsBytesSync(entry.value, flush: true);
        _target(entry.key);
        _validCli(parent.resolveSymbolicLinksSync() == parent.path);
        publishNewFile(source, target);
        written.add((source, target));
      }
      files.clear();
    } catch (_) {
      for (final (source, target) in written.reversed) {
        try {
          if (target.resolveSymbolicLinksSync() == target.path &&
              FileSystemEntity.identicalSync(source.path, target.path))
            target.deleteSync();
        } on FileSystemException {
          /* never delete an unverified replacement */
        }
      }
      for (final folder in created.reversed) {
        try {
          folder.deleteSync();
        } on FileSystemException {
          /* directory no longer empty */
        }
      }
      throw const Denied(400, 'Takeovers terminated. Check checkout.');
    } finally {
      staged.deleteSync(recursive: true);
    }
  }
}
