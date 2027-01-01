part of '../../factory_server.dart';

/// A disposable notes service and two local clients. None of these routes
/// are installed on the dashboard. No remote endpoint or user token is used.
class SyncExercise {
  SyncExercise() : _root = Directory.systemTemp.createTempSync('factory-sync-');
  final Directory _root;
  File _path(String name) {
    _allowed(const ['first', 'second', 'restored', 'server'].contains(name));
    return File(
      name == 'restored'
          ? p.join(_root.path, 'restored', 'profile.sqlite')
          : p.join(_root.path, '$name.db'),
    );
  }

  final _access = base64Url.encode(_random(32));
  HttpServer? _server;
  T _database<T>(String name, T Function(sql.Database db) action) {
    final db = sql.sqlite3.open(_path(name).path);
    try {
      db.execute('''
 PRAGMA trusted_schema=OFF;
 CREATE TABLE IF NOT EXISTS notes(id TEXT PRIMARY KEY, rev INTEGER, body TEXT);
 CREATE TABLE IF NOT EXISTS queue(seq INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS receipts(token TEXT PRIMARY KEY, payload TEXT, result TEXT);
 ''');
      return action(db);
    } finally {
      db.close();
    }
  }

  T _transaction<T>(sql.Database db, T Function() action) {
    db.execute('BEGIN IMMEDIATE');
    try {
      final result = action();
      db.execute('COMMIT');
      return result;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void enqueue(String client, String token, int base, String text) {
    _allowed(client != 'server');
    final payload = jsonEncode({
      'id': 'note',
      'token': token,
      'base': base,
      'body': text,
    });
    _database(
      client,
      (db) => db.execute('INSERT INTO queue(payload) VALUES(?)', [payload]),
    );
  }

  void _write(sql.Database db, RowData row) => db.execute(
    'INSERT OR REPLACE INTO notes VALUES(?,?,?)',
    [row['id'], row['rev'], row['body']],
  );
  (int, RowData) _apply(RowData change) => _database(
    'server',
    (db) => _transaction(db, () {
      final payload = lab.draftManifest(change);
      final receipt = db.select(
        'SELECT payload,result FROM receipts WHERE token=?',
        [change['token']],
      ).firstOrNull;
      if (receipt != null) {
        if (receipt['payload'] != payload)
          return (409, <String, dynamic>{'code': 'key_reuse'});
        return (200, jsonDecode(receipt['result']) as RowData);
      }
      final rev =
          db.select('SELECT rev FROM notes WHERE id=?', [
            change['id'],
          ]).firstOrNull?['rev'] ??
          0;
      if (rev != change['base'])
        return (409, <String, dynamic>{'code': 'conflict', 'rev': rev});
      final row = <String, dynamic>{
        'id': change['id'],
        'rev': rev + 1,
        'body': change['body'],
      };
      _write(db, row);
      db.execute('INSERT INTO receipts VALUES(?,?,?)', [
        change['token'],
        payload,
        jsonEncode(row),
      ]);
      return (200, row);
    }),
  );
  Future<Response> _handle(Request request) async {
    final size = request.contentLength ?? 0;
    if (request.method != 'POST' ||
        request.requestedUri.path != '/notes' ||
        request.headers['authorization'] != 'Bearer $_access' ||
        size < 1 ||
        size > 4096)
      return Response.badRequest();
    try {
      final raw = await request.readAsString();
      final data = decodeUniqueJson(raw);
      _allowed(
        data is RowData &&
            data.length == 4 &&
            data['base'] is int &&
            ['id', 'token', 'body'].every((k) => data[k] is String),
      );
      final (code, row) = _apply(data);
      return Response(
        code,
        body: jsonEncode(row),
        headers: {'content-type': 'application/json'},
      );
    } catch (_) {
      return Response.badRequest();
    }
  }

  Future<void> start() async {
    _allowed(_server == null);
    _server = await shelfIo.serve(_handle, InternetAddress.loopbackIPv4, 0);
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }

  Future<void> close() async {
    await stop();
    await _root.delete(recursive: true);
  }

  Future<RowData> restore() =>
      restoreProfileCopy(_path('first'), _path('restored').parent);
  Future<String> flush(String client, {bool loseReply = false}) async {
    _allowed(client != 'server' && _server != null);
    final item = _database(
      client,
      (db) => db
          .select('SELECT seq,payload FROM queue ORDER BY seq LIMIT 1')
          .firstOrNull,
    );
    if (item == null) return 'empty';
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5)
      ..findProxy = (_) => 'DIRECT';
    try {
      final request = await http.postUrl(
        Uri.parse('http://127.0.0.1:${_server!.port}/notes'),
      );
      final payload = utf8.encode(item['payload']);
      request
        ..followRedirects = false
        ..contentLength = payload.length
        ..headers.contentType = ContentType.json
        ..headers.set(HttpHeaders.authorizationHeader, 'Bearer $_access')
        ..add(payload);
      final response = await request.close().timeout(
        const Duration(seconds: 5),
      );
      _allowed(response.statusCode == 200 || response.statusCode == 409);
      final note = decodeUniqueJson(
        await response
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 5)),
      ) as RowData;
      if (response.statusCode == 409) return note['code'];
      if (loseReply) return 'interrupted';
      _database(
        client,
        (db) => _transaction(db, () {
          _write(db, note);
          db.execute('DELETE FROM queue WHERE seq=?', [item['seq']]);
        }),
      );
      return 'applied';
    } finally {
      http.close(force: true);
    }
  }

  int pending(String client) => _database(
    client,
    (db) => db.select('SELECT COUNT(*) FROM queue').single.values.first as int,
  );
  int get receipts => _database(
    'server',
    (db) =>
        db.select('SELECT COUNT(*) FROM receipts').single.values.first as int,
  );
  int get revision => _database(
    'server',
    (db) =>
        db.select("SELECT rev FROM notes WHERE id='note'").single['rev'] as int,
  );
}

Future<RowData> syncDrill() async {
  final exercise = SyncExercise();
  try {
    exercise
      ..enqueue('first', 'a-1', 0, 'A')
      ..enqueue('second', 'b-1', 0, 'B');
    await exercise.start();
    final interrupted = await exercise.flush('first', loseReply: true);
    await exercise.stop();
    final copy = await exercise.restore();
    await exercise.start();
    final replay = await exercise.flush('restored'),
        conflict = await exercise.flush('second');
    return {
      'first': interrupted,
      'integrity': copy['integrity'],
      'replay': replay,
      'second': conflict,
      'revision': exercise.revision,
      'receipts': exercise.receipts,
      'pending': exercise.pending('second'),
    };
  } finally {
    await exercise.close();
  }
}
