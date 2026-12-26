import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:factory_core/desktop_probe.dart';
import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:shelf/shelf_io.dart' as shelf;

typedef TaskVersion = (int, String, int, String);

List<TaskVersion> taskVersions(Map snapshot) => [
  for (final task in snapshot['tasks'] as List)
    (
      task['id'] as int,
      task['title'] as String,
      task['revision'] as int,
      task['state'] as String,
    ),
]..sort((a, b) => a.$1.compareTo(b.$1));

const _description = 'Übergabe · 東京 🧪';
const _comment = 'Prüfung abgeschlossen';
const _checklist = [
  {'title': 'Sicherung', 'done': true},
  {'title': 'Neustart', 'done': false},
];

/// A matching revision alone cannot prove that nested fields and the
/// original history survived a restart or an API boundary.
void verifyRestartCard(Map snapshot, Map original) {
  final card = (snapshot['tasks'] as List).single as Map;
  const same = DeepCollectionEquality();
  final events = card['events'] as List;
  if (card['project'] != 'softwarefactory' ||
      card['description'] != _description ||
      !same.equals(card['checklist'], _checklist) ||
      events.length != 3 ||
      events[0]['kind'] != 'comment' ||
      events[0]['message'] != _comment ||
      events[1]['kind'] != 'edited' ||
      events[2]['kind'] != 'created' ||
      !same.equals(card, original)) {
    throw StateError('Task details or history changed across restarts');
  }
}

const _run = 'restart-probe';
const _head = 'abcdabcdabcdabcdabcdabcdabcdabcdabcdabcd';
const _completed = {
  'commit': {'start': 1700000002, 'end': 1700000003, 'ok': true},
};

// Only used on the disposable profile with the first engine stopped. Reproduce
// a durable in-flight row without approving a task or launching a Git worker.
Future<void> _seedRun(Directory profile, int task) async {
  final store = await BoardStore.open(profile);
  try {
    await store.customStatement(
      'INSERT INTO operations (project,kind,id,body) VALUES(?,?,?,?)',
      [
        'softwarefactory',
        'run',
        _run,
        jsonEncode({
          'id': _run,
          'task': task,
          'version': 1,
          'created': 1700000000,
          'started': 1700000002,
          'stepStart': 1700000004,
          'state': 'running',
          'head': _head,
          'checks': ['commit', 'tree'],
          'active': 'tree',
          'results': _completed,
        }),
      ],
    );
  } finally {
    await store.close();
  }
}

/// Compare the operator view, the machine-readable report and the persistent
/// interruption marker. A second recovery must not append another gap.
int verifyRestartRun(int task, Map queue, Map timeline, {int? previousCursor}) {
  const interrupted = 'Interrupted · Testing required';
  final card = (queue['cards'] as List)
      .where((c) => (c['lines'] as List).firstOrNull == _run)
      .single;
  final action = (card['actions'] as List).single;
  if (queue['project'] != 'softwarefactory' ||
      card['title'] != '#$task · v1 · $interrupted' ||
      !card['lines'].contains(_head) ||
      !card['lines'].contains('commit ✓') ||
      action['op'] != 'close' ||
      action['ref'] != _run) {
    throw StateError('Unexpected recovered queue');
  }
  final cards = timeline['cards'] as List;
  final report = decodeUniqueJson(
    cards.singleWhere((c) => c['export'] != null)['export'],
  );
  final gap = cards.singleWhere((c) => c['eventKey'] == '$_run:foreman:Gap');
  final cursor = timeline['cursor'];
  if (timeline['project'] != 'softwarefactory' ||
      report['run'] != _run ||
      report['head'] != _head ||
      report['state'] != 'interrupted' ||
      !const DeepCollectionEquality().equals(report['steps'], _completed) ||
      gap['title'] != '#$task v1 · foreman · Gap' ||
      gap['finished'] != false ||
      gap['lines'][0] != _run ||
      gap['lines'][1] != interrupted ||
      cursor is! int ||
      cursor <= 0 ||
      (previousCursor != null && previousCursor != cursor)) {
    throw StateError('Unexpected recovered report or event cursor');
  }
  return cursor;
}

Future<int> _verifyOperations(
  int task,
  int? cursor,
  Future<Map> Function(Map) overview,
) async {
  const request = {'action': 'operations', 'project': 'softwarefactory'};
  return verifyRestartRun(
    task,
    await overview({...request, 'page': 'queue'}),
    await overview({
      ...request,
      'page': 'timeline',
      'op': 'report',
      'ref': _run,
    }),
    previousCursor: cursor,
  );
}

Future<Map> _readWeb(
  Directory root,
  Directory profile,
  RowData credentials,
  int task,
  int cursor,
) async {
  final app = await Dashboard.open(root, profile);
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  HttpServer? server;
  try {
    final local = server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    shelf.serveRequests(local, app.handler(local.port));
    Future<HttpClientResponse> request(
      String path, {
      String? cookie,
      Map? body,
    }) async {
      final uri = Uri.http('127.0.0.1:${local.port}', '/api/$path');
      final req = await client.openUrl(body == null ? 'GET' : 'POST', uri);
      req.followRedirects = false;
      req.headers.set('Origin', uri.origin);
      if (cookie != null) req.headers.set(HttpHeaders.cookieHeader, cookie);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        final bytes = utf8.encode(jsonEncode(body));
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final reply = await req.close();
      if (reply.statusCode != 200) throw StateError('Loopback $path failed');
      return reply;
    }

    Future<Map> read() async {
      final login = await request('login', body: credentials);
      final cookie = login.headers
          .value(HttpHeaders.setCookieHeader)!
          .split(';')
          .first;
      await login.drain<void>();
      await _verifyOperations(task, cursor, (body) async {
        final reply = await request('overview', cookie: cookie, body: body);
        return decodeUniqueJson(await reply.transform(utf8.decoder).join());
      });
      final snapshot = await request('snapshot', cookie: cookie);
      return decodeUniqueJson(await snapshot.transform(utf8.decoder).join());
    }

    return await read().timeout(const Duration(seconds: 20));
  } finally {
    client.close(force: true);
    await server?.close(force: true);
    await app.close();
  }
}

/// Restart the actual engine against an isolated profile, verify the original
/// backup and then reopen the profile through an independent Shelf listener.
Future<RowData> exerciseRestarts(
  Directory root,
  List<String> command,
  int cycles, {
  bool source = false,
  void Function(String step)? onStep,
}) async {
  if (cycles < 2 || cycles > 100)
    throw const FormatException('2 to 100 cycles required');
  final random = Random.secure();
  final credentials = {
    'name': 'admin',
    'password': base64Url.encode(List.generate(24, (_) => random.nextInt(256))),
  };
  late List<TaskVersion> initial;
  late Map original;
  late Map backup;
  int? cursor;
  final durations = <int>[];
  final temp = await Directory.systemTemp.createTemp('desktop-restarts-');
  try {
    final profile = Directory(temp.resolveSymbolicLinksSync());
    void verify(Map snapshot) {
      final current = taskVersions(snapshot);
      if (!const ListEquality<TaskVersion>().equals(initial, current)) {
        throw StateError('Task version changed across restarts');
      }
      verifyRestartCard(snapshot, original);
    }

    for (var i = 0; i < cycles; i++) {
      final timer = Stopwatch()..start();
      onStep?.call('engine start (cycle ${i + 1})');
      final engine = await DesktopProbe.launch(
        command,
        profile,
        root: root,
        workingDirectory: source ? root : null,
        // A cold Dart invocation also compiles native assets before setup.
        timeout: Duration(minutes: source ? 3 : 1),
      );
      try {
        onStep?.call('private session boundary (cycle ${i + 1})');
        final anonymous = await engine.expectStatus('snapshot', 401);
        if (anonymous['error'] != (i == 0 ? 'setup' : 'login') ||
            anonymous.containsKey('tasks') ||
            anonymous.containsKey('user')) {
          throw StateError('Unexpected unauthenticated desktop response');
        }
        onStep?.call('authentication (cycle ${i + 1})');
        await engine.call(i == 0 ? 'setup' : 'login', credentials);
        if (i == 0) {
          onStep?.call('card creation (cycle ${i + 1})');
          await engine.call('tasks', {
            'project': 'softwarefactory',
            'title': 'synthetic',
          });
          final first = taskVersions(await engine.call('snapshot')).single;
          if (first.$2 != 'synthetic' || first.$3 != 1)
            throw StateError('Expected one synthetic task');
          await engine.call('tasks', {
            'id': first.$1,
            'revision': first.$3,
            'patch': {
              'title': 'edited',
              'description': _description,
              'checklist': _checklist,
            },
          });
          await engine.call('tasks', {
            'id': first.$1,
            'revision': 2,
            'comment': _comment,
          });
          initial = [(first.$1, 'edited', 3, first.$4)];
          original = (await engine.call('snapshot'))['tasks'].single;
          onStep?.call('backup creation (cycle ${i + 1})');
          final receipt = await engine.call('overview', {
            'action': 'createBackup',
          });
          backup = (receipt['backups'] as List).singleWhere(
            (b) => b['file'] == receipt['created'],
          );
          if (backup['eligible'] != true ||
              backup['legacy'] != false ||
              !RegExp(r'^[a-f0-9]{64}$').hasMatch(backup['sha256'])) {
            throw StateError('Manual snapshot not verified');
          }
        }
        onStep?.call('stale revision (cycle ${i + 1})');
        await engine.expectStatus('tasks', 409, {
          'id': initial.single.$1,
          'revision': 1,
          'patch': {'title': 'stale'},
        });
        onStep?.call('desktop snapshot (cycle ${i + 1})');
        verify(await engine.call('snapshot'));
        if (i > 0) {
          onStep?.call('queue and report (cycle ${i + 1})');
          cursor = await _verifyOperations(
            initial.single.$1,
            cursor,
            (body) => engine.call('overview', body),
          );
        }
        if (i == cycles - 1) {
          onStep?.call('backup verification (cycle ${i + 1})');
          final receipt = await engine.call('overview', {
            'action': 'probeBackup',
            'file': backup['file'],
            'sha256': backup['sha256'],
          });
          final report = receipt['report'];
          if (report['tasks'] != 1 ||
              report['comments'] != 1 ||
              report['file'] != backup['file'] ||
              report['sha256'] != backup['sha256'])
            throw StateError('Backup mismatch');
          verify(await engine.call('snapshot'));
        }
      } finally {
        await engine.close();
      }
      durations.add(timer.elapsedMilliseconds);
      if (i == 0) {
        onStep?.call('prepare interrupted check');
        await _seedRun(profile, initial.single.$1);
      }
    }
    onStep?.call('loopback login and snapshot');
    verify(
      await _readWeb(root, profile, credentials, initial.single.$1, cursor!),
    );
    return {
      'cycles': cycles,
      'elapsedMs': durations,
      'tasks': initial.length,
      'backupVerified': true,
      'interruptedRunVerified': true,
    };
  } finally {
    await temp.delete(recursive: true);
  }
}
