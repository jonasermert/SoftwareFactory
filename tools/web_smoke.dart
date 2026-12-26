import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:factory_core/factory_core.dart'
    show decodeUniqueJson, orderHash;
import 'package:factory_core/public_status.dart';

import 'web_manifest.dart';

const _legacy = {
  'index.html',
  'factory.js',
  'Dashboard.js',
  'Status.js',
  'shared.js',
  'assets/index.css',
  'factory.svg',
  'NOTICES.md',
  'fonts/Geist.ttf',
  'fonts/GeistMono.ttf',
  'fonts/OFL.txt',
};

void _require(bool ok, String step) {
  if (!ok) throw StateError('Web check failed at $step');
}

void checkPublicStatus(Map status) {
  const keys = {
    'at',
    'components',
    'history',
    'incidents',
    'stored',
    'bulletins',
  };
  const fields = {'component', 'stage', 'severity', 'published', 'at'};
  const probes = {'api', 'board', 'catalog', 'reports', 'flutter', 'scheduler'};
  _require(
    status.length == keys.length && keys.containsAll(status.keys),
    'public fields',
  );
  final components = status['components'], history = status['history'];
  _require(
    components is Map && probes.containsAll(components.keys),
    'public probes',
  );
  _require(
    history is Map && probes.containsAll(history.keys),
    'public history',
  );
  _require(status['incidents'] is List, 'incidents');
  for (final incident in status['incidents']) {
    _require(
      incident is Map &&
          incident.length == 3 &&
          incident.keys.toSet().containsAll({'component', 'start', 'end'}) &&
          probes.contains(incident['component']),
      'public incident',
    );
  }
  _require(status['bulletins'] is List, 'bulletins');
  for (final row in status['bulletins']) {
    _require(
      row is Map &&
          row.length == fields.length &&
          fields.containsAll(row.keys) &&
          fields.every((k) => k == 'at' ? row[k] is int : row[k] is String),
      'public bulletin',
    );
  }
  _require(
    status['stored'] == true &&
        [
          'api',
          'board',
          'catalog',
        ].every((k) => status['components'][k] == true),
    'components',
  );
}

/// Restrict every request, including asset fetches, to one loopback server.
/// Do not forward cookies across sessions or follow redirects.
class WebProbe {
  WebProbe(this.port) {
    if (port < 1 || port > 65535) throw ArgumentError.value(port);
  }

  final int port;
  final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..findProxy = (_) => 'DIRECT';
  String? _cookie, _session;
  void close() => _client.close(force: true);

  Future<Uint8List> _get(
    String path, {
    Map? body,
    int status = 200,
    int limit = 16 * 1024 * 1024,
  }) async {
    final url = Uri.http('127.0.0.1:$port', '/$path');
    final request = await _client.openUrl(body == null ? 'GET' : 'POST', url);
    request.followRedirects = false;
    request.headers.set('Origin', url.origin);
    if (_cookie != null) {
      request.headers.set('Cookie', _cookie!);
      request.headers.set('X-Factory-Session', _session!);
    }
    if (body != null) {
      request.headers.contentType = ContentType.json;
      final encoded = utf8.encode(jsonEncode(body));
      request.contentLength = encoded.length;
      request.add(encoded);
    }
    final response = await request.close().timeout(const Duration(seconds: 30));
    _require(response.statusCode == status, 'HTTP $status for $path');
    final bytes = BytesBuilder(copy: false);
    await for (final piece in response.timeout(const Duration(seconds: 30))) {
      _require(bytes.length + piece.length <= limit, 'response limit');
      bytes.add(piece);
    }
    final data = bytes.takeBytes();
    if (path == 'api/login') {
      final sid = _object(data)['sid'];
      final cookie = response.cookies.singleOrNull;
      _require(
        sid is int &&
            sid > 0 &&
            cookie != null &&
            cookie.name == 'factory_$port' &&
            cookie.value.isNotEmpty &&
            cookie.path == '/api' &&
            cookie.httpOnly &&
            cookie.sameSite == SameSite.strict,
        'session',
      );
      _cookie = '${cookie!.name}=${cookie.value}';
      _session = sid.toString();
    }
    return data;
  }

  Map _object(List<int> bytes) {
    try {
      final value = decodeUniqueJson(utf8.decode(bytes));
      if (value is Map) return value;
    } on FormatException {
      throw StateError('Web check failed at JSON encoding');
    }
    throw StateError('Web check failed at JSON structure');
  }

  Future<Map> _json(String path, [Map? body]) async =>
      _object(await _get(path, body: body));

  // The served checksums can be internally consistent yet describe a different
  // build. Compare with the exact bytes prepared locally before trusting them.
  Future<Map> _manifest(String? expected) async {
    final bytes = await _get('version.json');
    if (expected != null) {
      _require(
        sha256.convert(bytes) == sha256.convert(utf8.encode(expected)),
        'prepared web manifest',
      );
    }
    return _object(bytes);
  }

  Future<void> ready(
    String commit,
    String version, {
    required String expectedManifest,
  }) async {
    for (var i = 0; ; i++) {
      try {
        if ((await _json('api/health'))['status'] == 'ok') break;
      } on IOException {
        if (i >= 59) rethrow;
      }
      if (i >= 59) throw StateError('Web startup timeout');
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    final manifest = await _manifest(expectedManifest);
    _require(
      manifest['commit'] == commit && manifest['version'] == version,
      'build identity',
    );
  }

  Future<void> login(String password) async {
    await _get('api/login', body: {'name': 'admin', 'password': password});
    final user = (await _json('api/snapshot'))['user'];
    _require(
      user is Map &&
          user['role'] == 'admin' &&
          user['name'] == 'admin' &&
          user['sid'] is int &&
          user['sid'].toString() == _session,
      'administrator',
    );
  }

  Future<Map> snapshot() => _json('api/snapshot');

  Future<String> board(
    String title, {
    required bool create,
    required String? previous,
  }) async {
    _require(create == (previous == null), 'board check order');
    // Only the isolated, newly bootstrapped acceptance volume may be edited.
    const project = 'demobooks';
    const item = 'Übergabe · 確認';
    final expected = '$title updated';
    String? winner = previous;
    if (create) {
      final before = (await _json('api/snapshot'))['tasks'] as List;
      _require(before.isEmpty, 'empty acceptance board');
      final created = await _json('api/tasks', {
        'project': project,
        'title': title,
        'checklist': [
          {'title': item, 'done': false},
        ],
      });
      final card = (created['tasks'] as List).single as Map;
      final initialStep = (card['checklist'] as List).single;
      _require(
        card['id'] is int &&
            card['id'] > 0 &&
            card['revision'] == 1 &&
            card['title'] == title &&
            initialStep['title'] == item &&
            initialStep['done'] == false &&
            card['project'] == project,
        'first revision',
      );
      final initial = {'id': card['id'], 'revision': 1};
      final updated = await _json('api/tasks', {
        ...initial,
        'patch': {
          'title': expected,
          'checklist': [
            {'title': item, 'done': true},
          ],
        },
      });
      final saved = (updated['tasks'] as List).single as Map;
      final step = (saved['checklist'] as List).single;
      _require(
        saved['id'] == card['id'] &&
            step['title'] == item &&
            step['done'] == true &&
            saved['events'].length == 2 &&
            saved['events'].first['kind'] == 'edited' &&
            saved['events'].last['kind'] == 'created',
        'saved task and history',
      );
      // Canonical JSON ignores object key order, but retains array order,
      // event details and the exact task ID across conflict and restart.
      winner = orderHash(saved);
      // Reusing the stale revision must fail without modifying the winner.
      final conflict = await _get(
        'api/tasks',
        status: 409,
        body: {
          ...initial,
          'patch': {'title': '$title stale'},
        },
      );
      _require(_object(conflict)['error'] == 'stale', 'conflict receipt');
    }
    final tasks = (await _json('api/snapshot'))['tasks'] as List;
    _require(
      tasks.length == 1 &&
          tasks.first['title'] == expected &&
          tasks.first['revision'] == 2 &&
          tasks.first['project'] == project &&
          orderHash(tasks.first) == winner,
      'persisted second revision',
    );
    final logout = await _json('api/account', {'action': 'logout'});
    _require(logout['signedOut'] == true, 'logout receipt');
    // Keep the old cookie and session ID on purpose to verify revocation.
    await _get('api/snapshot', status: 401);
    return winner!;
  }

  Future<void> smoke({bool? flutter, String? expectedManifest}) async {
    _require(_cookie == null, 'anonymous smoke test');
    final index = await _get('');
    final entry = utf8.decode(index);
    final dart = flutter ?? entry.contains('flutter_bootstrap.js');
    _require(
      entry.contains(dart ? 'flutter_bootstrap.js' : '/factory.js') &&
          sha256.convert(index) == sha256.convert(await _get('status')),
      'entry point',
    );
    final hashes = (await _manifest(expectedManifest))['hashes'] as Map;
    _require(
      hashes.length <= 512 &&
          hashes.keys.toSet().containsAll(
            dart ? requiredFlutterAssets : _legacy,
          ),
      'required assets',
    );
    for (final path in hashes.keys.cast<String>()) {
      _require(
        validWebAsset(path) && RegExp(r'^[a-f0-9]{64}$').hasMatch(hashes[path]),
        'asset name or checksum',
      );
      final contents = await _get(path, limit: 64 * 1024 * 1024);
      _require(
        contents.isNotEmpty &&
            sha256.convert(contents).toString() == hashes[path],
        'asset $path',
      );
    }
    try {
      checkPublicStatus(
        decodePublicStatus(utf8.decode(await _get('api/status'))),
      );
    } on FormatException {
      throw StateError('Web check failed at public observation');
    }
    await _get('api/snapshot', status: 401);
  }
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty)
    throw const FormatException('Run without arguments on loopback port 8765');
  final web = WebProbe(8765);
  try {
    await web.smoke();
    stdout.writeln('Web smoke test passed');
  } finally {
    web.close();
  }
}
