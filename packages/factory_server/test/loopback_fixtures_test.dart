import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory folder;
  late File db;
  late HttpClient client;
  late Uri endpoint;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('fixture-test-');
    db = File(p.join(folder.path, 'events.db'));
    client = HttpClient()..findProxy = (_) => 'DIRECT';
  });
  tearDown(() {
    client.close(force: true);
    folder.deleteSync(recursive: true);
  });
  Future<ChangeFeed> start({int delay = 0}) async {
    final feed = await ChangeFeed.start(
      db,
      delay: Duration(milliseconds: delay),
    );
    addTearDown(feed.close);
    endpoint = feed.uri;
    expect(endpoint.host, '127.0.0.1');
    return feed;
  }

  Future<dynamic> send({
    Uri? target,
    Object? body,
    String? query,
    String? host,
    String? origin,
    String? media,
    int code = 200,
  }) async {
    final req = await client.openUrl(
      body == null ? 'GET' : 'POST',
      target ?? (query == null ? endpoint : endpoint.replace(query: query)),
    );
    req.followRedirects = false;
    if (host != null) req.headers.set('Host', host);
    if (origin != null) req.headers.set('Origin', origin);
    if (body != null) {
      req.headers.set('Content-Type', media ?? 'application/json');
      final bytes = utf8.encode(body is String ? body : jsonEncode(body));
      req.contentLength = bytes.length;
      req.add(bytes);
    }
    final res = await req.close();
    final data = await res.transform(utf8.decoder).join();
    expect(res.statusCode, code);
    return jsonDecode(data);
  }

  const first = {'id': 'first', 'key': 'order', 'value': 25};
  test('timeout after commit, repeat, restart and conflict preserve a single operation', () async {
    final service = await start(delay: 550);
    final pending = send(body: first, code: 201);
    await expectLater(
      pending.timeout(const Duration(milliseconds: 150)),
      throwsA(isA<TimeoutException>()),
    );
    expect(await send(body: first), {'seq': 1, 'duplicate': true});
    expect(await pending, {'seq': 1, 'duplicate': false});
    await service.close();
    await start();
    expect(await send(body: first), {'seq': 1, 'duplicate': true});
    for (final changed in [
      {'value': 26},
      {'key': 'other'},
    ]) {
      expect(await send(body: {...first, ...changed}, code: 409), {
        'error': 'operation changed',
      });
    }
    expect((await send())['events'], [
      {'seq': 1, 'key': 'order', 'value': 25, 'deleted': false},
    ]);
  });

  test('fixed cursor window, zero values and subsequent deletion', () async {
    await start();
    for (final k in ['one', 'two']) {
      await send(body: {'id': k, 'key': k, 'value': 0}, code: 201);
    }
    expect(await send(query: 'limit=1'), {
      'until': 2,
      'more': true,
      'events': [
        {'seq': 1, 'key': 'one', 'value': 0, 'deleted': false},
      ],
    });
    await send(body: {'id': 'del', 'key': 'one', 'value': null}, code: 201);
    expect(await send(query: 'after=1&until=2'), {
      'until': 2,
      'more': false,
      'events': [
        {'seq': 2, 'key': 'two', 'value': 0, 'deleted': false},
      ],
    });
    expect((await send(query: 'after=2'))['events'], [
      {'seq': 3, 'key': 'one', 'value': null, 'deleted': true},
    ]);
    expect((await send())['events'], hasLength(3));
  });

  test(
    'invalid origin, host, path, cursor, media and payload cannot write data',
    () async {
      await start();
      await send(body: first, host: 'untrusted.invalid', code: 403);
      await send(body: first, origin: 'http://localhost', code: 403);
      await send(body: first, target: endpoint.resolve('/unknown'), code: 403);
      for (final q in [
        'limit',
        'limit=0',
        'limit=101',
        'limit=1&limit=2',
        'after=-1',
        'until=1',
        'after=1',
        'other=1',
        'limit=0x40',
      ]) {
        await send(query: q, code: 400);
      }
      for (final bad in [
        'x' * 1025,
        '{"id":"a","id":"b","key":"note","value":2}',
        [],
        {},
        {...first, 'extra': true},
        {...first, 'id': '1' * 65},
        {...first, 'key': 'a/b'},
        {...first, 'value': true},
        {...first, 'value': 1.5},
      ]) {
        await send(body: bad, code: 400);
      }
      await send(body: first, media: 'text/plain', code: 400);
      expect((await send())['events'], isEmpty);
    },
  );

  test('contract fixture serves exact routes, status codes and JSON on an ephemeral local port', () async {
    final server = await serveContractRoutes({
      '/notes': [
        200,
        ['ok'],
      ],
      '/notes?id=1': [
        503,
        {'error': 'out'},
      ],
    });
    expect(server.address.address, '127.0.0.1');
    endpoint = Uri.http('127.0.0.1:${server.port}', '/notes');
    try {
      expect(await send(), ['ok']);
      expect(await send(query: 'id=1', code: 503), {'error': 'out'});
      expect(await send(target: endpoint.resolve('/none'), code: 404), isNull);
    } finally {
      await server.close(force: true);
    }
    await expectLater(
      Socket.connect(
        endpoint.host,
        endpoint.port,
        timeout: const Duration(seconds: 3),
      ),
      throwsA(isA<SocketException>()),
    );
  });

  test(
    'invalid ports, malformed routes and path redirects are rejected',
    () async {
      await expectLater(
        ChangeFeed.start(db, port: 65536),
        throwsFormatException,
      );
      await expectLater(
        serveContractRoutes({
          '/bad': [700, null],
        }),
        throwsFormatException,
      );
      if (!Platform.isWindows) {
        Link(db.path).createSync(p.join(folder.path, 'outside'));
        await expectLater(ChangeFeed.start(db), throwsFormatException);
      }
    },
  );
}
