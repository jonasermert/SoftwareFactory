part of '../../factory_server.dart';

typedef NodeSender = Future<RowData> Function(RowData event);
String _secret() => base64Url.encode(_random(32)).replaceAll('=', '');
double _epoch() => DateTime.now().microsecondsSinceEpoch / 1000000;
String _arch(String machine) =>
    const {'x86_64': 'amd64', 'aarch64': 'arm64'}[machine.toLowerCase()] ??
    machine.toLowerCase();

Future<RowData> machineProfile(Directory folder, int slots) async {
  final profile = await captureEnvironment(folder);
  const fields = {
    'git': 'git',
    'python': 'python',
    'dartSdkVersion': 'dart',
    'frameworkVersion': 'flutter',
  };
  return nodeCapabilities({
    'os': profile['os'],
    'arch': _arch(profile['arch']),
    'slots': slots,
    'actions': gitChecks,
    'sdks': {
      for (final entry in (profile['tools'] as Map).entries)
        if (fields.containsKey(entry.key)) fields[entry.key]!: entry.value,
    },
  });
}

class NodeOutbox {
  NodeOutbox(this.file);
  final File file;
  T _withDb<T>(T Function(sql.Database db) action) {
    _evidence(
      !FileSystemEntity.isLinkSync(file.path) &&
          !FileSystemEntity.isLinkSync(file.parent.path),
    );
    final db = sql.sqlite3.open(file.path);
    try {
      _protect(file.path, 0x180);
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute(
        'CREATE TABLE IF NOT EXISTS pending(id TEXT PRIMARY KEY,body TEXT)',
      );
      return action(db);
    } finally {
      db.close();
    }
  }

  void add(RowData event) => _withDb(
    (db) => db.execute('INSERT OR IGNORE INTO pending VALUES(?,?)', [
      evidenceDigest(event),
      jsonEncode(event),
    ]),
  );
  Future<bool> flush(NodeSender send) async {
    final known = await send({'op': 'sync'});
    var cancel = known['cancel'] as bool;
    final pending = _withDb(
      (db) => db
          .select('SELECT id,body FROM pending ORDER BY rowid')
          .map((r) => (r['id'] as String, r['body'] as String))
          .toList(),
    );
    for (final (id, raw) in pending) {
      if (!(known['received'] as List).contains(id)) {
        final event = jsonDecode(raw) as RowData;
        _evidence(
          evidenceDigest(event) == id &&
              ['progress', 'result', 'stopped'].contains(event['op']),
        );
        final response = await send({...event, 'event': id});
        _evidence(response['event'] == id);
        cancel = cancel || response['cancel'] == true;
      }
      _withDb((db) => db.execute('DELETE FROM pending WHERE id=?', [id]));
    }
    return cancel;
  }
}

Future<RowData> nodeSend(int port, RowData payload) async {
  _evidence(port > 0 && port <= 65535);
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..findProxy = (_) => 'DIRECT';
  Future<RowData> send() async {
    final uri = Uri.http('127.0.0.1:$port', '/api/node');
    final request = await client.postUrl(uri);
    request.followRedirects = false;
    request.headers.set('Origin', uri.origin);
    request.headers.contentType = ContentType.json;
    final body = utf8.encode(jsonEncode(payload));
    request.contentLength = body.length;
    request.add(body);
    final response = await request.close();
    _evidence(response.statusCode == 200);
    final bytes = <int>[];
    await for (final block in response) {
      _evidence(bytes.length + block.length <= 65536);
      bytes.addAll(block);
    }
    return jsonDecode(utf8.decode(bytes)) as RowData;
  }

  try {
    return await send().timeout(const Duration(seconds: 10));
  } finally {
    client.close(force: true);
  }
}

Future<RowData?> isolatedCheck(
  Directory root,
  RowData profile,
  String node,
  RowData receipt, {
  Future<bool> Function(String, RowData)? notify,
}) async {
  final head = receipt['head'] as String;
  _sha(head);
  final checks = (receipt['checks'] as List).cast<String>();
  _evidence(checks.isNotEmpty && checks.every(gitChecks.contains));
  _evidence(
    p.isAbsolute(root.path) &&
        !FileSystemEntity.isLinkSync(root.path) &&
        FileSystemEntity.typeSync(
              p.join(root.path, '.git'),
              followLinks: false,
            ) ==
            FileSystemEntityType.directory,
  );
  final top = await _inspectGit(root, ['rev-parse', '--show-toplevel']);
  _evidence(
    Directory(top).resolveSymbolicLinksSync() ==
        root.resolveSymbolicLinksSync(),
  );
  final remote = await _inspectGit(root, [
    'remote',
    'get-url',
    '--all',
    'origin',
  ]);
  _evidence(
    matchesGitOrigin(remote, profile['repository']) &&
        await _inspectGit(root, ['rev-parse', '--verify', '$head^{commit}']) ==
            head,
  );
  final temp = Directory.systemTemp.createTempSync('factory-isolated-');
  var clean = false;
  final results = <String, dynamic>{};
  late RowData environment;
  try {
    final private = Directory(p.join(temp.path, 'source'));
    final env = <String, String>{
      for (final entry in Platform.environment.entries)
        if (!entry.key.toUpperCase().startsWith('GIT_')) entry.key: entry.value,
      'GIT_CONFIG_NOSYSTEM': '1',
      'GIT_CONFIG_GLOBAL': Platform.isWindows ? 'NUL' : '/dev/null',
      'GIT_TERMINAL_PROMPT': '0',
      'GIT_NO_LAZY_FETCH': '1',
      'GIT_ALLOW_PROTOCOL': 'file',
    };
    final runner = LocalProcesses(
      (text, {required isError}) {},
      inherit: false,
      environment: env,
    );
    Future<void> invoke(List<String> args) async {
      final command = Command('.', [
        'git',
        '-c',
        'core.hooksPath=${p.join(temp.path, "no-hooks")}',
        ...args,
      ]);
      _evidence(
        await runner.run(
              command,
              temp,
              const Duration(minutes: 1),
              Cancellation(),
            ) ==
            0,
      );
    }

    await invoke([
      'clone',
      '--local',
      '--no-hardlinks',
      '--no-checkout',
      '--',
      root.path,
      private.path,
    ]);
    await invoke(['-C', private.path, 'checkout', '--detach', head]);
    _evidence(await _inspectGit(private, ['rev-parse', 'HEAD']) == head);
    environment = await captureEnvironment(packageRoot(private, profile));
    for (final step in checks) {
      final start = _epoch();
      final ok = await gitCheck(private, head, step);
      final result = {'ok': ok, 'start': start, 'end': _epoch()};
      results[step] = result;
      if (notify != null && await notify(step, result) || !ok) break;
    }
  } finally {
    try {
      temp.deleteSync(recursive: true);
      clean = true;
    } on FileSystemException {
      clean = false;
    }
  }
  if (results.length < checks.length &&
      results.values.every((r) => r['ok'] == true)) {
    _evidence(clean);
    return null;
  }
  final report = {
    'run': receipt['id'],
    'node': node,
    'commit': head,
    'order': receipt['sha'],
    'profile': environment,
    'results': results,
    'clean': clean,
  };
  return {'report': report, 'sha256': evidenceDigest(report)};
}

int? _loadPercent() {
  if (Platform.isWindows) return null;
  try {
    final load = ffi.DynamicLibrary.process()
        .lookupFunction<
          ffi.Int32 Function(ffi.Pointer<ffi.Double>, ffi.Int32),
          int Function(ffi.Pointer<ffi.Double>, int)
        >('getloadavg');
    return using((arena) {
      final value = arena<ffi.Double>();
      return load(value, 1) == 1
          ? min(100, (100 * value.value / Platform.numberOfProcessors).round())
          : null;
    });
  } catch (_) {
    return null;
  }
}

void _savePrivate(File file, RowData data) {
  _evidence(
    !FileSystemEntity.isLinkSync(file.path) &&
        !FileSystemEntity.isLinkSync(file.parent.path),
  );
  final tmp = File('${file.path}-${_identifier()}')
    ..createSync(exclusive: true);
  try {
    _protect(tmp.path, 0x180);
    tmp.writeAsStringSync(jsonEncode(data), flush: true);
    tmp.renameSync(file.path);
  } finally {
    if (tmp.existsSync()) tmp.deleteSync();
  }
}

class NodeClient {
  NodeClient(this.state, this.catalog);
  final Directory state;
  final Map<String, RowData> catalog;
  Future<void> run(
    List<String> args, {
    required String Function(String) prompt,
    required void Function(String) show,
    NodeSender? transport,
  }) async {
    if (args.length == 1 && args.first == 'profile') {
      show(
        const JsonEncoder.withIndent('  ')
            .convert(await machineProfile(Directory.current, 1)),
      );
      return;
    }
    final options =
        (ArgParser()
              ..addOption('slots', defaultsTo: '1')
              ..addOption('run')
              ..addOption('load-percent'))
            .parse(args);
    _evidence(options.rest.length == 4);
    final op = options.rest.first,
        key = options.rest[1],
        node = options.rest[2],
        port = int.parse(options.rest[3]);
    final slots = int.parse(options['slots']),
        load = options['load-percent'] == null
            ? _loadPercent()
            : int.parse(options['load-percent']);
    final id = options['run'];
    _evidence(
      ['pair', 'claim', 'heartbeat', 'run', 'upload', 'stopped'].contains(op) &&
          port > 0 &&
          port <= 65535 &&
          RegExp(r'^[a-f0-9]{32}$').hasMatch(node) &&
          (load == null || load >= 0 && load <= 100) &&
          catalog.containsKey(key),
    );
    if (!['pair', 'heartbeat'].contains(op))
      _evidence(id is String && RegExp(r'^[a-f0-9]{32}$').hasMatch(id));
    final folder = Directory(p.join(state.path, 'nodes'));
    await _privateDirectory(folder);
    final file = File(p.join(folder.path, node));
    _evidence(!FileSystemEntity.isLinkSync(file.path));
    final send = transport ?? (RowData event) => nodeSend(port, event);
    final capabilities = await machineProfile(Directory.current, slots);
    if (op == 'pair') {
      final auth = {'token': _secret(), 'project': key, 'node': node};
      final response = await send({
        ...auth,
        'op': 'accept',
        'capabilities': capabilities,
        'code': prompt('Unique code: '),
      });
      _evidence(response['mark'] == _digest(auth['token']!).substring(0, 16));
      _savePrivate(file, auth);
      show('Compare fingerprints in the release center: ${response["mark"]}');
      return;
    }
    final auth = jsonDecode(file.readAsStringSync()) as RowData;
    _evidence(
      auth['node'] == node && auth['project'] == key && auth['token'] is String,
    );
    final heartbeat = await send({
      ...auth,
      'op': 'heartbeat',
      'capabilities': capabilities,
      'loadPercent': load,
      'sentAt': _epoch().floor(),
    });
    show(jsonEncode(heartbeat));
    if (op == 'heartbeat') return;
    final target = File(p.join(folder.path, '$node-$id.json'));
    _evidence(!FileSystemEntity.isLinkSync(target.path));
    if (op == 'claim') {
      final receipt = await send({...auth, 'op': 'claim', 'run': id});
      _evidence(receipt['id'] == id && receipt['lease'] is String);
      _savePrivate(target, receipt);
      show('Reserved until ${receipt["until"]}');
      return;
    }
    final receipt = jsonDecode(target.readAsStringSync()) as RowData;
    _evidence(receipt['id'] == id);
    final out = NodeOutbox(File(p.setExtension(target.path, '.sqlite3')));
    final request = {...auth, 'run': id, 'lease': receipt['lease']};
    Future<RowData> transmit(RowData event) => send({...event, ...request});
    if (op == 'run') {
      final links = File(p.join(state.path, 'projects.json'));
      _evidence(!FileSystemEntity.isLinkSync(links.path));
      final root = Directory(jsonDecode(links.readAsStringSync())[key]);
      await transmit({'op': 'begin'});
      final packet = await isolatedCheck(
        root,
        catalog[key]!,
        node,
        receipt,
        notify: (step, value) async {
          out.add({'op': 'progress', 'step': step, 'value': value});
          try {
            return await out.flush(transmit);
          } on Exception {
            return false;
          }
        },
      );
      out.add(
        packet == null
            ? {
                'op': 'stopped',
                'reason': 'Confirmed abandonment, local check terminated.',
              }
            : {'op': 'result', 'packet': packet},
      );
    } else if (op == 'stopped') {
      final reason = prompt('Standstill checked locally. Reason: ').trim();
      _evidence(reason.isNotEmpty && reason.runes.length <= 300);
      out.add({'op': 'stopped', 'reason': reason});
    }
    await out.flush(transmit);
    show('Confirmed reconciliation');
  }
}
