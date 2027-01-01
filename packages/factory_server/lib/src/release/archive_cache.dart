part of '../../factory_server.dart';

const _archiveLimit = 64 * 1024 * 1024;
typedef ArchiveFetch = Stream<List<int>> Function(Uri url);

Stream<List<int>> _downloadArchive(Uri url, int limit) async* {
  const timeout = Duration(seconds: 30);
  final client = HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(url).timeout(timeout);
    request.followRedirects = false;
    final response = await request.close().timeout(timeout);
    _evidence(
      response.statusCode == HttpStatus.ok &&
          response.redirects.isEmpty &&
          response.contentLength <= limit,
    );
    yield* response.timeout(timeout);
  } finally {
    client.close(force: true);
  }
}

Future<void> _stageDownloadedArchive(
  File file,
  Stream<List<int>> source,
  int limit,
) async {
  final handle = await file.open(mode: FileMode.write);
  try {
    var size = 0;
    await for (final chunk in source) {
      size += chunk.length;
      _evidence(size <= limit);
      await handle.writeFrom(chunk);
    }
    _evidence(size > 0);
    await handle.flush();
  } finally {
    await handle.close();
  }
}

/// Only an explicit allowlist enables a network fetch. Existing bytes are
/// verified on every request and never replaced on failure.
Future<RowData> cacheArchive(
  Directory folder,
  RowData entry, {
  List<String> hosts = const [],
  ArchiveFetch? fetch,
}) async {
  final String digest = entry['sha256'];
  _allowed(
    RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) &&
        !FileSystemEntity.isLinkSync(folder.path),
    'cache or sha256',
  );
  final target = File(p.join(folder.path, digest));
  Future<void> verify(File file) async {
    _allowed(
      _featureType(file.path) == FileSystemEntityType.file &&
          file.lengthSync() > 0 &&
          file.lengthSync() <= _archiveLimit,
      'cache entry',
    );
    _allowed(await _labHash(file) == digest, 'size or digest');
  }

  if (_featureType(target.path) != FileSystemEntityType.notFound) {
    await verify(target);
    return {'sha256': digest, 'source': 'cache'};
  }
  _allowed(hosts.isNotEmpty, 'offline cache miss');
  final String raw = entry['url'];
  final match = RegExp(r'^https://([a-z0-9.-]+)(/[A-Za-z0-9_./+-]+)$')
      .firstMatch(raw);
  _allowed(
    match != null &&
        hosts.contains(match[1]) &&
        !match[2]!.split('/').contains('..'),
    'unapproved endpoint',
  );
  final url = Uri.parse(raw);
  _allowed(
    url.host == match![1] && url.toString() == raw,
    'unapproved endpoint',
  );
  await _privateDirectory(folder);
  final stage = await folder.createTemp('.archive-');
  try {
    _protect(stage.path, 0x1c0);
    final file = File(p.join(stage.path, 'artifact'));
    await _stageDownloadedArchive(
      file,
      fetch == null ? _downloadArchive(url, _archiveLimit) : fetch(url),
      _archiveLimit,
    );
    await verify(file);
    _protect(file.path, 0x180);
    _publishNew(file, target);
    return {'sha256': digest, 'source': 'download'};
  } finally {
    await stage.delete(recursive: true);
  }
}
