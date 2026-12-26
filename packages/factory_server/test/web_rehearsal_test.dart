import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  late WebVersions versions;
  late HttpServer listener;
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  tearDownAll(() => client.close(force: true));
  File file(String name) => File('${root.path}/$name');
  setUp(() async {
    root = await Directory.systemTemp.createTemp('web build ');
    file('index.html').writeAsStringSync('shell');
    file('main.dart.js').writeAsStringSync('old');
    file('.env').writeAsStringSync('ignored');
    versions = WebVersions(root);
    listener = await versions.serve(base: '/demo/');
  });
  tearDown(() async {
    await listener.close(force: true);
    await root.delete(recursive: true);
  });
  Future<(int, String, String?)> get(
    String path, {
    String? tag,
    String accept = 'text/html',
    String? host,
  }) async {
    final req = await client.getUrl(
      Uri.parse('http://127.0.0.1:${listener.port}$path'),
    );
    req.headers.set('accept', accept);
    if (tag != null) req.headers.set('if-none-match', tag);
    if (host != null) req.headers.set('host', host);
    final res = await req.close();
    if (res.statusCode != 404)
      expect(res.headers.value('cache-control'), 'no-cache');
    return (
      res.statusCode,
      await res.transform(utf8.decoder).join(),
      res.headers.value('etag'),
    );
  }

  test('deep reload requires HTML inside the mount', () async {
    for (final path in ['/demo/notes/42?x=3', '/demo/']) {
      final response = await get(path);
      expect(response.$1, 200);
      expect(response.$2, 'shell');
    }
    for (final path in [
      '/notes',
      '/demo/assets/missing.png',
      '/demo/%2e%2e/x',
      '/demo/%5Cfiles',
      '/demo/.env',
    ]) {
      expect((await get(path)).$1, 404, reason: path);
    }
    expect((await get('/demo/x', accept: 'application/json')).$1, 404);
    expect((await get('/demo/', host: 'external.invalid')).$1, 404);
    for (final path in ['demo', '/demo', '//', '/../', '/bad?/']) {
      await expectLater(versions.serve(base: path), throwsFormatException);
    }
  });
  test('preserve last good bytes, strong tags and single rollback', () async {
    const route = '/demo/main.dart.js';
    final tag = (await get(route)).$3;
    expect(tag, '"${sha256.convert(utf8.encode('old'))}"');
    expect((await get(route, tag: tag)).$1, 304);
    file('main.dart.js').writeAsStringSync('new');
    expect(
      () => versions.activate(root, versions.manifest),
      throwsFormatException,
    );
    expect((await get(route)).$2, 'old');
    expect(versions.rollback, throwsStateError);
    final hashes = WebSnapshot(root).manifest;
    expect(() => hashes.clear(), throwsUnsupportedError);
    versions.activate(root, hashes);
    file('main.dart.js').deleteSync();
    final result = await get(route, tag: tag);
    expect(result.$1, 200);
    expect(result.$2, 'new');
    expect(() => versions.activate(root, hashes), throwsFormatException);
    versions.rollback();
    expect((await get(route)).$2, 'old');
    expect(versions.rollback, throwsStateError);
  });
  test('reject empty shell and oversized sparse build', () {
    file('index.html').writeAsStringSync('');
    expect(() => WebSnapshot(root), throwsFormatException);
    file('index.html').writeAsStringSync('shell');
    final large = file('huge').openSync(mode: FileMode.write);
    large.truncateSync(256 * 1024 * 1024 + 1);
    large.closeSync();
    expect(() => WebSnapshot(root), throwsFormatException);
  });
  if (!Platform.isWindows)
    test('refuse linked assets including hidden paths', () {
      Link(file('.hidden').path).createSync(file('main.dart.js').path);
      expect(() => WebSnapshot(root), throwsFormatException);
    });
  Future<String> wire(String first, [String last = '']) async {
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      listener.port,
    );
    try {
      socket.write(first);
      await socket.flush();
      if (last.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        socket.write(last);
        await socket.flush();
      }
      return await socket
          .cast<List<int>>()
          .transform(ascii.decoder)
          .join()
          .timeout(const Duration(seconds: 5));
    } finally {
      socket.destroy();
    }
  }

  test('raw dot paths are refused before URI normalization even across packets', () async {
    final headers =
        ' HTTP/1.1\r\nHost: 127.0.0.1:${listener.port}\r\nAccept: text/html\r\n\r\n';
    for (final dots in ['..', '%2E%2e', '.%2e', '%2E.']) {
      final result = await wire(
        'GET /demo/sub/${dots[0]}',
        '${dots.substring(1)}/main.dart.js$headers',
      );
      expect(result, startsWith('HTTP/1.1 404'));
      expect(result, isNot(contains('old')));
    }
    final result = await wire(
      'GET /demo/index.html?q=/../x$headers',
      'GET /demo/sub/../main.dart.js$headers',
    );
    expect(result, startsWith('HTTP/1.1 200'));
    expect(result, endsWith('shell'));
  });

  test('a cache hit omits representation headers and has no body', () async {
    final tag = (await get('/demo/main.dart.js')).$3;
    final result = await wire(
      'GET /demo/main.dart.js HTTP/1.1\r\nHost: 127.0.0.1:${listener.port}\r\nIf-None-Match: $tag\r\n\r\n',
    );
    expect(result, startsWith('HTTP/1.1 304'));
    expect(result.toLowerCase(), isNot(contains('\r\ncontent-length:')));
    expect(result.toLowerCase(), isNot(contains('\r\ncontent-type:')));
    expect(result, endsWith('\r\n\r\n'));
  });
}
