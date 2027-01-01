part of '../../factory_server.dart';

typedef GeneratorRun = Future<String> Function(
  List<String> arguments,
  Directory directory,
);

Future<String> _invokeGenerator(
  List<String> arguments,
  Directory directory,
) async {
  final tool = _tool(Platform.isWindows ? 'java.exe' : 'java');
  _allowed(tool != null);
  final out = StringBuffer();
  _allowed(
    await _trialExec(
          tool!,
          arguments,
          directory,
          300,
          onBytes: (b, {required isError}) {
            if (!isError && out.length < 4096) out.write(latin1.decode(b));
          },
        ) ==
        0,
  );
  return out.toString().trim();
}

Future<String> _generatorFileDigest(File jar) async =>
    (await sha256.bind(jar.openRead()).first).toString();

/// Only the text extensions normalized by the original operator are compared
/// with LF. Binary data and the generated files on disk stay unchanged.
Future<Map<String, String>> _clientFiles(Directory root) async {
  _allowed(root.existsSync() && _unlinked(root));
  final files = <String, String>{};
  final entries = await root.list(recursive: true, followLinks: false).toList();
  for (final entry in entries.sortedBy((e) => e.path)) {
    _allowed(_unlinked(entry));
    if (entry is Directory) continue;
    _allowed(entry is File);
    final file = entry as File;
    final identity = await _storageIdentity(file);
    _allowed(identity != null);
    final name = p.split(p.relative(file.path, from: root.path)).join('/');
    if (['.dart', '.md', '.yaml', '.json'].contains(p.extension(name))) {
      final raw = await file.readAsBytes();
      final normalized = BytesBuilder(copy: false);
      var start = 0;
      for (var i = 1; i < raw.length; i++) {
        if (raw[i] == 10 && raw[i - 1] == 13) {
          normalized.add(Uint8List.sublistView(raw, start, i - 1));
          start = i;
        }
      }
      normalized.add(Uint8List.sublistView(raw, start));
      files[name] = sha256.convert(normalized.takeBytes()).toString();
    } else {
      files[name] = await _generatorFileDigest(file);
    }
    _allowed(_unlinked(file) && await _storageIdentity(file) == identity);
  }
  return files;
}

/// Runs a trusted local JAR with the current user's permissions. CLI only.
Future<RowData> generateDartClient(
  File spec,
  File jar,
  Directory destination, {
  required String version,
  required String sha,
  Directory? baseline,
  GeneratorRun run = _invokeGenerator,
}) async {
  final source = File(jar.resolveSymbolicLinksSync());
  _allowed(
    p.extension(source.path) == '.jar' &&
        version.trim().isNotEmpty &&
        await _generatorFileDigest(source) == sha,
    'tool digest',
  );
  final parent = Directory(
    destination.absolute.parent.resolveSymbolicLinksSync(),
  );
  final output = Directory(
    p.join(parent.path, p.basename(destination.absolute.path)),
  );
  _allowed(_featureType(output.path) == FileSystemEntityType.notFound);
  final raw = lab.generatorSchema(
    decodeUniqueJson(await spec.readAsString()) as RowData,
  );
  final previous = baseline == null
      ? <String, String>{}
      : await _clientFiles(baseline);
  final root = await parent.createTemp('.factory-client-');
  try {
    final tool = await source.copy(p.join(root.path, 'generator.jar'));
    final cmd = ['-jar', tool.path];
    _allowed(
      await _generatorFileDigest(tool) == sha &&
          await run([...cmd, 'version'], root) == version,
      'tool version',
    );
    final clients = <Directory>[];
    final results = <Map<String, String>>[];
    for (var i = 0; i < 2; i++) {
      final stage = await Directory(p.join(root.path, '$i')).create();
      await File(p.join(stage.path, 'schema.json'))
          .writeAsBytes(raw, flush: true);
      _allowed(await _generatorFileDigest(tool) == sha && _unlinked(tool));
      await run([
        ...cmd,
        'generate',
        '-g',
        'dart',
        '-i',
        'schema.json',
        '-o',
        'client',
        '--additional-properties=hideGenerationTimestamp=true',
      ], stage);
      final client = Directory(p.join(stage.path, 'client'));
      final files = await _clientFiles(client);
      _allowed(
        files.keys.any(
          (name) => name.startsWith('lib/') && name.endsWith('.dart'),
        ),
        'no Dart library',
      );
      clients.add(client);
      results.add(files);
    }
    final files = results.first;
    const equality = MapEquality<String, String>();
    _allowed(
      equality.equals(files, results.last) &&
          equality.equals(files, await _clientFiles(clients.first)),
      'generator drift',
    );
    final changed = {
      ...previous.keys,
      ...files.keys,
    }.where((name) => previous[name] != files[name]).sorted();
    _moveNew(clients.first, output);
    return {
      'version': version,
      'tool': sha,
      'contract': sha256.convert(raw).toString(),
      'files': files,
      'changed': changed,
    };
  } finally {
    await root.delete(recursive: true);
  }
}
