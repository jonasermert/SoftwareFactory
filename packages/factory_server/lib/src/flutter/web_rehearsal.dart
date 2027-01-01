part of '../../factory_server.dart';

/// One immutable web build, including the bytes covered by the manifest.
/// Requests never read the worktree, so an update cannot mix old and new files
/// inside a single response.
final class WebSnapshot {
  final Map<String, Uint8List> _files;
  final Map<String, String> manifest;

  WebSnapshot._(this._files)
    : manifest = Map.unmodifiable({
        for (final entry in _files.entries)
          entry.key: sha256.convert(entry.value).toString(),
      });

  factory WebSnapshot(Directory folder) {
    final root = Directory(folder.resolveSymbolicLinksSync());
    var remaining = 256 * 1024 * 1024;
    final files = <String, Uint8List>{};
    for (final entry in root.listSync(recursive: true, followLinks: false)) {
      if (entry is Link || entry.resolveSymbolicLinksSync() != entry.path) {
        throw const FormatException('Linked web asset');
      }
      if (entry is! File) continue;
      final parts = p.split(p.relative(entry.path, from: root.path));
      if (parts.any((part) => part.startsWith('.'))) continue;
      if (parts.any((part) => part.contains('\\') || part.contains('\x00'))) {
        throw const FormatException('Unsafe web asset');
      }
      if (entry.statSync().type != FileSystemEntityType.file ||
          entry.lengthSync() > remaining)
        throw const FormatException('Invalid or oversized web build');
      final bytes = _deliveryInput(entry, remaining);
      remaining -= bytes.length;
      files[parts.join('/')] = bytes;
    }
    if (files['index.html']?.isNotEmpty != true)
      throw const FormatException('index.html required');
    return WebSnapshot._(files);
  }
}

/// Keep exactly one rollback point. A rejected candidate changes neither slot.
final class WebVersions {
  WebSnapshot _current;
  WebSnapshot? _previous;
  WebVersions(Directory folder) : _current = WebSnapshot(folder);
  Map<String, String> get manifest => _current.manifest;

  void activate(Directory folder, Map<String, String> expected) {
    final next = WebSnapshot(folder);
    if (!const MapEquality<String, String>().equals(next.manifest, expected)) {
      throw const FormatException('Candidate digest mismatch');
    }
    _previous = _current;
    _current = next;
  }

  void rollback() {
    _current = _previous ?? (throw StateError('No previous build'));
    _previous = null;
  }

  Future<HttpServer> serve({String base = '/'}) async {
    if (!base.startsWith('/') ||
        !base.endsWith('/') ||
        ['..', '//', '\\', '?', '#'].any(base.contains) ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(base)) {
      throw const FormatException('Invalid base path');
    }
    final server = await _previewServer();
    server.defaultResponseHeaders.removeAll(HttpHeaders.contentTypeHeader);
    shelfIo.serveRequests(
      server.map((request) {
        request.response.persistentConnection = false;
        return request;
      }),
      (request) {
        Response absent() => Response.notFound('Not found');
        if (request.method != 'GET' ||
            request.headers['host'] != '127.0.0.1:${server.port}')
          return absent();
        String path;
        try {
          path = Uri.decodeComponent(request.requestedUri.path);
        } on FormatException {
          return absent();
        }
        if (!path.startsWith(base) ||
            path.contains('\\') ||
            path.contains('\x00') ||
            path.split('/').contains('..'))
          return absent();
        var name = path.substring(base.length);
        final build = _current;
        if (name.isEmpty ||
            !build._files.containsKey(name) &&
                !name.split('/').last.contains('.') &&
                (request.headers['accept'] ?? '').contains('text/html')) {
          name = 'index.html';
        }
        final bytes = build._files[name];
        if (bytes == null) return absent();
        final tag = '"${build.manifest[name]}"';
        final headers = {'etag': tag, 'cache-control': 'no-cache'};
        if (request.headers['if-none-match'] == tag)
          return Response(
            304,
            body: const Stream<List<int>>.empty(),
            headers: headers,
          );
        return Response.ok(
          bytes,
          headers: {
            ...headers,
            'content-type': lookupMimeType(name) ?? 'application/octet-stream',
            'content-length': '${bytes.length}',
          },
        );
      },
    );
    return server;
  }
}
