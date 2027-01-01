part of '../../factory_server.dart';

/// Synthetic accountless change feed. The CLI owns a temporary database.
/// A test can reopen the same file to simulate a process restart.
class ChangeFeed {
  ChangeFeed._(this._socket, this._db, this._delay);
  final HttpServer _socket;
  final sql.Database _db;
  final Duration _delay;
  bool _closed = false;
  Uri get uri => Uri.http('127.0.0.1:${_socket.port}', '/changes');

  static Future<ChangeFeed> start(
    File file, {
    int port = 0,
    Duration delay = Duration.zero,
  }) async {
    if (port < 0 || port > 65535 || FileSystemEntity.isLinkSync(file.path))
      throw const FormatException('Invalid feed');
    final db = sql.sqlite3.open(file.path);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('PRAGMA busy_timeout=5000');
      db.execute(
        'CREATE TABLE IF NOT EXISTS feed(seq INTEGER PRIMARY KEY,id TEXT UNIQUE,k TEXT,v INTEGER)',
      );
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      final feed = ChangeFeed._(server, db, delay);
      shelfIo.serveRequests(server, feed._handle);
      return feed;
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _socket.close(force: true);
    } finally {
      _db.close();
    }
  }

  (int, RowData) _commit(dynamic event) {
    final key = RegExp(r'^[a-z0-9_-]{1,64}$');
    if (event is! RowData ||
        event.length != 3 ||
        !event.containsKey('value') ||
        event['id'] is! String ||
        !key.hasMatch(event['id']) ||
        event['key'] is! String ||
        !key.hasMatch(event['key']) ||
        event['value'] != null && event['value'] is! int)
      throw const FormatException();
    _db.execute('BEGIN IMMEDIATE');
    try {
      final previous = _db.select('SELECT seq,k,v FROM feed WHERE id=?', [
        event['id'],
      ]);
      if (previous.isNotEmpty) {
        final row = previous.single;
        _db.execute('COMMIT');
        if (row['k'] != event['key'] || row['v'] != event['value'])
          return (409, {'error': 'operation changed'});
        return (200, {'seq': row['seq'], 'duplicate': true});
      }
      _db.execute('INSERT INTO feed(id,k,v) VALUES(?,?,?)', [
        event['id'],
        event['key'],
        event['value'],
      ]);
      final seq = _db.lastInsertRowId;
      _db.execute('COMMIT');
      return (201, {'seq': seq, 'duplicate': false});
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  RowData _page(Uri uri) {
    final last =
        _db.select('SELECT COALESCE(MAX(seq),0) FROM feed').single.values.single
            as int;
    final query = <String, int>{};
    if (uri.query.isNotEmpty) {
      for (final part in uri.query.split('&')) {
        final equals = part.indexOf('=');
        if (equals < 0) throw const FormatException();
        final value = Uri.decodeQueryComponent(part.substring(equals + 1));
        if (value.isEmpty) continue;
        final name = Uri.decodeQueryComponent(part.substring(0, equals));
        if (!const ['after', 'until', 'limit'].contains(name) ||
            query.containsKey(name))
          throw const FormatException();
        query[name] = int.parse(value, radix: 10);
      }
    }
    final after = query['after'] ?? 0,
        until = query['until'] ?? last,
        limit = query['limit'] ?? 50;
    if (after < 0 || after > until || until > last || limit < 1 || limit > 100)
      throw const FormatException();
    final rows = _db.select(
      'SELECT seq,k,v FROM feed WHERE seq>? AND seq<=? ORDER BY seq LIMIT ?',
      [after, until, limit + 1],
    );
    return {
      'until': until,
      'more': rows.length > limit,
      'events': [
        for (final row in rows.take(limit))
          {
            'seq': row['seq'],
            'key': row['k'],
            'value': row['v'],
            'deleted': row['v'] == null,
          },
      ],
    };
  }

  Future<Response> _handle(Request request) async {
    Response reply(int code, [RowData data = const {}]) => Response(
      code,
      body: lab.journeyFixtureJson(data),
      headers: const {'content-type': 'application/json'},
    );
    if (_closed) return reply(503);
    if (request.headers['host'] != uri.authority ||
        (request.headers['origin'] ?? '').isNotEmpty ||
        request.requestedUri.path != '/changes')
      return reply(403);
    try {
      if (request.method == 'GET')
        return reply(200, _page(request.requestedUri));
      if (request.method != 'POST') return reply(501);
      final size = request.contentLength ?? 0;
      if (size < 1 || size > 1024 || request.mimeType != 'application/json')
        return reply(400);
      final body = <int>[];
      await for (final chunk in request.read().timeout(
        const Duration(seconds: 5),
      )) {
        if (body.length + chunk.length > size) return reply(400);
        body.addAll(chunk);
      }
      if (_closed || body.length != size) return reply(400);
      final (code, data) = _commit(decodeUniqueJson(utf8.decode(body)));
      if (code == 201 && _delay > Duration.zero)
        await Future<void>.delayed(_delay);
      return reply(code, data);
    } on FormatException {
      return reply(400);
    } on TimeoutException {
      return reply(400);
    } on IOException {
      return reply(400);
    }
  }
}

/// Phase 294 responses have no authorization and are served only on a
/// private, ephemeral IPv4 loopback listener. Match the complete request
/// target, including the query, as the contract fixture does.
Future<HttpServer> serveContractRoutes(RowData routes) async {
  final replies = <String, (int, List<int>)>{};
  for (final entry in routes.entries) {
    final row = entry.value as List;
    final code = int.parse(row.first.toString());
    if (!entry.key.startsWith('/') ||
        row.length != 2 ||
        code < 200 ||
        code > 599)
      throw const FormatException('Invalid route');
    replies[entry.key] = (code, utf8.encode(lab.journeyFixtureJson(row.last)));
  }
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final host = '127.0.0.1:${server.port}';
  shelfIo.serveRequests(server, (Request request) {
    if (request.headers['host'] != host)
      return Response.forbidden('Access denied');
    if (request.method != 'GET') return Response(501);
    final (code, body) =
        replies['/${request.url}'] ?? (404, utf8.encode('null'));
    return Response(
      code,
      body: body,
      headers: const {'content-type': 'application/json'},
    );
  });
  return server;
}

/// Keep synthetic data separate from operator state and release the listener
/// and SQLite handle before cleaning up the disposable folder.
Future<void> runLoopbackFixture(List<String> args) async {
  final done = Completer<void>();
  final watchers = [
    for (final signal in [
      ProcessSignal.sigint,
      if (!Platform.isWindows) ProcessSignal.sigterm,
    ])
      signal.watch().listen((_) {
        if (!done.isCompleted) done.complete();
      }),
  ];
  try {
    if (args case ['api-fixture', final file]) {
      final plan = decodeUniqueJson(await File(file).readAsString()) as RowData;
      final server = await serveContractRoutes(plan['routes']);
      try {
        stdout.writeln('http://127.0.0.1:${server.port}');
        await stdout.flush();
        await done.future;
      } finally {
        await server.close(force: true);
      }
    } else {
      final parser = ArgParser()..addOption('port', defaultsTo: '0');
      final options = parser.parse(args.skip(1));
      if (args.first != 'sync-fixture' || options.rest.isNotEmpty)
        throw const FormatException();
      final port = int.parse(options.option('port')!, radix: 10);
      final temp = await Directory.systemTemp.createTemp('factory-changes-');
      try {
        final feed = await ChangeFeed.start(
          File(p.join(temp.path, 'events.db')),
          port: port,
        );
        try {
          stdout.writeln(feed.uri);
          await stdout.flush();
          await done.future;
        } finally {
          await feed.close();
        }
      } finally {
        await temp.delete(recursive: true);
      }
    }
  } finally {
    for (final sub in watchers) {
      await sub.cancel();
    }
  }
}
