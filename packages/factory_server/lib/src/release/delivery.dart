part of '../../factory_server.dart';

class _FileDigest implements Sink<Digest> {
  late final Digest value;
  @override
  void add(Digest d) {
    value = d;
  }

  @override
  void close() {}
}

void _checkDelivery(File archive, Map<String, String> expected) {
  final input = zip.InputFileStream(archive.path);
  final remaining = {...expected};
  try {
    final directory = zip.ZipDirectory();
    for (final h in directory.headers(input, verify: true)) {
      final expectedHash = remaining.remove(h.filename);
      final member = h.file;
      _allowed(
        expectedHash != null &&
            member != null &&
            member.filename == h.filename &&
            member.uncompressedSize == h.uncompressedSize &&
            h.generalPurposeBitFlag & 1 == 0,
      );
      final digest = _FileDigest(),
          convert = sha256.startChunkedConversion(digest);
      final stream = zip.SinkOutputStream(convert);
      member!
        ..verify = true
        ..throwOnError = true
        ..decompress(stream);
      stream.flush();
      convert.close();
      _allowed(
        stream.length == h.uncompressedSize &&
            digest.value.toString() == expectedHash,
        'Checksum total',
      );
    }
    _allowed(
      remaining.isEmpty &&
          directory.filePosition >= 0 &&
          directory.totalCentralDirectoryEntries == expected.length,
      'Archive damaged',
    );
  } finally {
    input.closeSync();
  }
}

Uint8List _deliveryInput(File file, int limit) {
  _allowed(
    file.existsSync() &&
        !FileSystemEntity.isLinkSync(file.path) &&
        file.lengthSync() <= limit,
  );
  final bytes = file.readAsBytesSync();
  _allowed(bytes.length <= limit);
  return bytes;
}

bool _safeGroup(String s) =>
    RegExp(r'^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$').hasMatch(s) &&
    !s.endsWith('.') &&
    !RegExp(
      r'^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\.|$)',
      caseSensitive: false,
    ).hasMatch(s);
Future<List<String>> toolDigest(
  String path,
  String version,
  String source,
) async {
  final file = File(File(path).resolveSymbolicLinksSync());
  _allowed(file.existsSync());
  final digest = await sha256.bind(file.openRead()).first;
  return [file.path, version, source, digest.toString()];
}

/// Prepare an offline handoff only. The caller supplies the keyring separately.
/// Rehash every staged member before publishing with an exclusive atomic move.
Future<RowData> prepareDelivery(
  Directory root,
  File manifest,
  File signature,
  File keyring,
  String identity,
  String commit,
  File destination,
) async {
  final raw = _deliveryInput(manifest, 1000000);
  final sig = _deliveryInput(signature, 64);
  final keys = decodeUniqueJson(
    utf8.decode(_deliveryInput(keyring, 1000000)),
  ) as RowData;
  final verdict = await lab.verifyEvidence(identity, keys, raw, sig);
  _allowed(verdict == 'match', 'Signature verification failed.');
  final spec = decodeUniqueJson(utf8.decode(raw)) as RowData;
  _sha(commit);
  _allowed(
    identity.isNotEmpty &&
        spec['signer'] == identity &&
        spec['commit'] == commit,
  );
  final String date = spec['expires'];
  final expiry = DateTime.parse(date);
  final today = DateTime.now();
  _allowed(
    RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(date) &&
        expiry.toIso8601String().startsWith('${date}T') &&
        !expiry.isBefore(DateTime(today.year, today.month, today.day)),
    'Expired',
  );
  final List items = spec['files'];
  _allowed(
    (spec['instructions'] as String).trim().isNotEmpty && items.isNotEmpty,
  );
  final entries = <(String, String, String)>[];
  for (final item in items) {
    final String path = item['path'];
    final group = <String>[
      item['store'],
      item['locale'],
      p.posix.basename(path),
    ];
    _allowed(group.every(_safeGroup));
    entries.add((path, group.join('/'), item['sha256']));
  }
  return _stageArchive(
    root,
    destination,
    raw,
    entries,
    sig: sig,
    commit: commit,
  );
}

/// Prepare drafts for internal tests or store review. These archives carry no
/// signature and can never be accepted as a signed delivery.
Future<RowData> stageDraft(
  String kind,
  Directory root,
  File input,
  File destination,
) async {
  final data = decodeUniqueJson(utf8.decode(_deliveryInput(input, 1000000)));
  final entries = <(String, String, String)>[];
  final RowData manifest;
  if (kind == 'store') {
    final groups = lab.storeGroups(data);
    manifest = groups;
    for (final group in groups.entries) {
      for (final e in group.value.entries)
        entries.add((e.key, '${group.key}/${e.key}', e.value));
    }
  } else {
    _allowed(
      kind == 'bundle' &&
          data is RowData &&
          data.containsKey('expires') &&
          data.containsKey('instructions'),
    );
    final approved = Map<String, String>.from(data['approved']);
    manifest = {
      'files': approved,
      'instructions': data['instructions'],
      'expires': data['expires'],
    };
    for (final e in approved.entries)
      entries.add((e.key, 'files/${e.key}', e.value));
  }
  return _stageArchive(
    root,
    destination,
    utf8.encode(lab.draftManifest(manifest)),
    entries,
  );
}

Future<RowData> _stageArchive(
  Directory root,
  File destination,
  List<int> raw,
  List<(String, String, String)> entries, {
  List<int>? sig,
  String? commit,
}) async {
  final source = _platformRoot(root.path);
  final parent = _platformRoot(destination.absolute.parent.path);
  final target = File(p.join(parent.path, p.basename(destination.path)));
  _allowed(
    FileSystemEntity.typeSync(target.path, followLinks: false) ==
        FileSystemEntityType.notFound,
  );
  final temp = parent.createTempSync('.delivery-');
  try {
    final staged = File(p.join(temp.path, 'candidate.zip'));
    final expected = {
      'manifest.json': sha256.convert(raw).toString(),
      if (sig != null) 'manifest.sig': sha256.convert(sig).toString(),
    };
    final writer = zipio.ZipFileEncoder()
      ..create(staged.path, level: zipio.ZipFileEncoder.store);
    final names = <String>{};
    try {
      writer.addArchiveFile(zip.ArchiveFile.bytes('manifest.json', raw));
      if (sig != null)
        writer.addArchiveFile(zip.ArchiveFile.bytes('manifest.sig', sig));
      for (final (path, name, hash) in entries) {
        final parts = path.split('/');
        _allowed(
          !lab.blockedForExport(path) &&
              !path.contains(RegExp(r'[:\\\x00]')) &&
              parts.every((s) => s.isNotEmpty && s != '.' && s != '..') &&
              RegExp(r'^[a-f0-9]{64}$').hasMatch(hash),
        );
        _allowed(names.add(name.toLowerCase()), 'Path or collision');
        final file = File(p.joinAll([source.path, ...parts]));
        _allowed(
          p.isWithin(source.path, file.path) &&
              file.existsSync() &&
              _unlinked(file),
        );
        final before = await _storageIdentity(file);
        _allowed(before != null);
        writer.addFileSync(file, name);
        _allowed(_unlinked(file) && await _storageIdentity(file) == before);
        expected[name] = hash;
      }
    } finally {
      writer.closeSync();
    }
    _checkDelivery(staged, expected);
    final checksum = await sha256.bind(staged.openRead()).first;
    _moveNew(staged, target);
    return {
      if (commit != null) 'commit': commit,
      'count': names.length,
      'sha256': checksum.toString(),
    };
  } finally {
    await temp.delete(recursive: true);
  }
}
