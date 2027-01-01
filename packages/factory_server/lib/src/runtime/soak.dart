part of '../../factory_server.dart';

Directory _soakFolder(String key) {
  _allowed(RegExp(r'^[0-9a-f]{32}$').hasMatch(key));
  return Directory(
    p.join(
      Directory.systemTemp.resolveSymbolicLinksSync(),
      'factory-soak-$key',
    ),
  );
}

/// The worker only accepts an empty, disposable directory under system temp.
/// The parent kills this process while the second transaction remains open.
Future<void> soakWorker(String key) async {
  final dir = _soakFolder(key);
  _allowed(_unlinked(dir) && dir.listSync().isEmpty);
  final store = await BoardStore._open(dir, true);
  try {
    final records = _Records(store, 'soak');
    await store.write(() async {
      for (final (index, state) in [
        'running',
        'waiting',
        'passed',
        'cancelling',
      ].indexed) {
        await records.record({
          'id': '$index',
          'task': index,
          'version': 1,
          'created': 1,
          'state': state,
          'results': <String, dynamic>{},
        });
      }
    });
    await store.write(() async {
      await store.customStatement(
        "DELETE FROM operations WHERE project='soak'",
      );
      stdout.writeln('ready');
      await stdout.flush();
      await Future<void>.delayed(const Duration(seconds: 60));
      throw TimeoutException('No crash signal');
    });
  } finally {
    await store.close();
  }
}

Future<RowData> _crashQueue(Directory folder, String key) async {
  final child = await Process.start(
    Platform.resolvedExecutable,
    [
      if (Platform.script.path.endsWith('.dart')) Platform.script.toFilePath(),
      '--soak-worker',
      key,
    ],
    environment: checkEnvironment(Platform.environment),
    includeParentEnvironment: false,
  );
  unawaited(child.stdin.close());
  final errors = child.stderr.drain<void>();
  try {
    final result = await child.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .firstWhere((line) => line == 'ready')
        .timeout(const Duration(minutes: 3));
    _allowed(result == 'ready');
  } finally {
    child.kill(ProcessSignal.sigkill);
    await child.exitCode.timeout(const Duration(seconds: 10));
    await errors;
  }
  const expected = {
    '0': 'interrupted',
    '1': 'waiting',
    '2': 'passed',
    '3': 'interrupted',
  };
  final store = await BoardStore._open(folder, true);
  try {
    await _recoverBoard(store);
    await _recoverBoard(store);
    final records = _Records(store, 'soak');
    final queue = {
      for (final row in await records.all('run')) row['id']: row['state'],
    };
    final reports = {
      for (final event in (await records.all('event')).reversed)
        if (event['step'] == 'run') event['run']: event['state'],
    };
    const equality = DeepCollectionEquality();
    return {
      'queue': queue,
      'reports': reports,
      'consistent':
          equality.equals(queue, expected) &&
          equality.equals(reports, expected),
    };
  } finally {
    await store.close();
  }
}

class _SoakReceiver {
  final received = <String>{};
  var writes = 0, drop = false;
  String? expected;
  Future<void> handle(HttpRequest request) async {
    final response = request.response;
    try {
      _allowed(
        request.method == 'POST' &&
            request.uri.path == '/api/node' &&
            request.contentLength > 0 &&
            request.contentLength <= 4096,
      );
      final message =
          jsonDecode(await utf8.decoder.bind(request).join()) as RowData;
      final RowData result;
      if (message['op'] == 'sync') {
        result = {'received': received.toList(), 'cancel': false};
      } else {
        final id = message.remove('event');
        _allowed(id == expected && id == evidenceDigest(message));
        writes++;
        received.add(id);
        if (drop) {
          drop = false;
          final socket = await response.detachSocket(writeHeaders: false);
          socket.destroy();
          return;
        }
        result = {'event': id, 'cancel': false};
      }
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode(result));
    } catch (_) {
      response.statusCode = 400;
    }
    await response.close();
  }
}

Future<void> exerciseNodeOutbox(
  File file,
  int cycles,
  void Function(RowData row) write,
) async {
  _allowed(
    cycles >= 1 &&
        cycles <= 100000 &&
        _featureType(file.path) == FileSystemEntityType.notFound,
  );
  final receiver = _SoakReceiver();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen(receiver.handle);
  Future<RowData> send(RowData event) => nodeSend(server.port, event);
  try {
    for (var i = 0; i < cycles; i++) {
      final timer = Stopwatch()..start();
      final event = <String, dynamic>{
        'op': 'progress',
        'step': 'tree',
        'value': i,
      };
      final digest = evidenceDigest(event);
      receiver.received.clear();
      receiver.expected = digest;
      receiver.drop = i % 3 == 0;
      final before = receiver.writes;
      final box = NodeOutbox(file)..add(event);
      String? fault;
      try {
        await box.flush(send);
      } on IOException {
        if (!receiver.received.contains(digest)) rethrow;
        fault = 'ack_lost';
        await NodeOutbox(file).flush(send);
      }
      final empty = box._withDb(
        (db) => db.select('SELECT 1 FROM pending LIMIT 1').isEmpty,
      );
      final rss = ProcessInfo.currentRss;
      write({
        'index': i, 'elapsedMs': timer.elapsedMilliseconds,
        'memoryMetric': 'dart.processRss', 'dartRssBytes': rss,
        // Existing JSONL readers require this wire field.
        'pythonBytes': rss, 'fault': fault,
        'consistent':
            empty &&
            receiver.writes == before + 1 &&
            receiver.received.length == 1 &&
            receiver.received.single == digest,
      });
    }
  } finally {
    await server.close(force: true);
  }
}

Future<RowData> summarizeSoak(
  Stream<String> lines,
  int memoryBytes,
  int latencyMs,
) async {
  _allowed(memoryBytes > 0 && latencyMs > 0);
  final errors = <String, int>{};
  void add(String error) =>
      errors.update(error, (count) => count + 1, ifAbsent: () => 1);
  int count = 0, peak = 0, slowest = 0;
  String? metric;
  await for (final line in lines) {
    final row = decodeUniqueJson(line) as RowData;
    _allowed(
      [
            'index',
            'elapsedMs',
            'pythonBytes',
          ].every((key) => row[key] is int && row[key] >= 0) &&
          row.containsKey('consistent') &&
          row.containsKey('fault'),
      'Measurement data invalid',
    );
    final source = row['memoryMetric'] ?? 'python.tracemalloc';
    metric ??= source;
    _allowed(
      metric == source &&
          (source == 'python.tracemalloc' ||
              source == 'dart.processRss' &&
                  row['dartRssBytes'] == row['pythonBytes']),
      'Incompatible memory measurements',
    );
    if (row['index'] != count) add('sequence');
    if (row['consistent'] != true) add('inconsistent');
    if (row['fault'] != null)
      add(row['fault'] == 'ack_lost' ? 'ack_lost' : 'unexpected');
    peak = max(peak, row['pythonBytes'] as int);
    slowest = max(slowest, row['elapsedMs'] as int);
    count++;
  }
  return {
    'cycles': count,
    'errors': errors,
    'maxPythonBytes': peak,
    if (metric == 'dart.processRss') ...{
      'memoryMetric': metric,
      'maxDartRssBytes': peak,
    },
    'maxLatencyMs': slowest,
    'passed':
        count > 0 &&
        errors.containsKey('ack_lost') &&
        errors.length == 1 &&
        peak <= memoryBytes &&
        slowest <= latencyMs,
  };
}

Future<RowData> runnerSoak(
  File log, {
  int cycles = 100,
  int mib = 64,
  int ms = 2000,
  bool read = false,
}) async {
  _allowed(
    cycles >= 1 &&
        cycles <= 100000 &&
        mib >= 1 &&
        mib <= 8796093022207 &&
        ms >= 1,
  );
  RowData? recovery;
  if (!read) {
    log.createSync(exclusive: true);
    _protect(log.path, 0x180);
    final key = _identifier();
    final dir = _soakFolder(key);
    _allowed(_featureType(dir.path) == FileSystemEntityType.notFound);
    await _privateDirectory(dir);
    try {
      recovery = await _crashQueue(dir, key);
      final output = log.openSync(mode: FileMode.writeOnlyAppend);
      try {
        await exerciseNodeOutbox(
          File(p.join(dir.path, 'pending.sqlite3')),
          cycles,
          (row) {
            output.writeStringSync('${jsonEncode(row)}\n');
            output.flushSync();
          },
        );
      } finally {
        output.closeSync();
      }
    } finally {
      await dir.delete(recursive: true);
    }
  }
  final report = await summarizeSoak(
    log.openRead().transform(utf8.decoder).transform(const LineSplitter()),
    mib * 1048576,
    ms,
  );
  report['recovery'] = recovery;
  if (recovery != null &&
      (recovery['consistent'] != true || report['cycles'] != cycles))
    report['passed'] = false;
  return report;
}
