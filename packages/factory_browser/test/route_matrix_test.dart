import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_browser/compatibility.dart';
import 'package:factory_browser/reference_board.dart';
import 'package:test/test.dart';

import 'live_backup.dart';

const project = 'softwarefactory';
const password = 'test-only-password';

/// Keep the request data and the ephemeral credentials inside the fixture.
/// Compare response keys, not secrets, randomly generated IDs or timestamps.
Future<Map<String, Object>> exercise(
  int port, {
  Directory? referenceScratch,
}) async {
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  final host = '127.0.0.1:$port';
  final result = <String, Object>{};
  final visited = <String>{};
  var role = 'anonymous';
  String? cookie, sid, snapshotTag;
  int? excludedId;
  Future<Map> probe(
    String label,
    String path, {
    Map? body,
    int? status,
    bool stale = false,
    bool validOrigin = true,
    bool jsonType = true,
    String? conditional,
  }) async {
    final verb = body == null ? 'GET' : 'POST';
    final id = '$role $verb $path $label';
    expect(result.containsKey(id), isFalse);
    visited.add('$verb $path');
    final req = await client.openUrl(verb, Uri.http(host, path));
    req.followRedirects = false;
    if (conditional != null) {
      req.headers.set('If-None-Match', '"unrelated", $conditional');
    }
    req.headers.set(
      'Origin',
      validOrigin ? 'http://$host' : 'https://other.invalid',
    );
    if (cookie != null) req.headers.set('Cookie', cookie!);
    if (sid != null)
      req.headers.set('X-Factory-Session', stale ? '99999999' : sid!);
    if (body != null) {
      req.headers.contentType = jsonType ? ContentType.json : ContentType.text;
      // The reference server closes on header rejection without consuming
      // any body. Test header precedence with an empty POST in those cases.
      final data = validOrigin && jsonType
          ? utf8.encode(jsonEncode(body))
          : <int>[];
      req.contentLength = data.length;
      req.add(data);
    }
    final response = await req.close().timeout(const Duration(seconds: 30));
    final bytes = await response.fold<List<int>>(
      [],
      (all, part) => all..addAll(part),
    );
    final code = response.statusCode;
    if (status != null) expect(code, status, reason: id);
    expect(code, lessThan(500), reason: id);
    if (path == '/api/snapshot' && (code == 200 || code == 304)) {
      final tag = response.headers.value('etag');
      expect(
        response.headers.value('cache-control'),
        'private, no-store',
        reason: id,
      );
      if (code == 304) {
        expect(conditional, isNotNull);
        expect(tag, conditional, reason: id);
        expect(bytes, isEmpty, reason: id);
      } else {
        expect(tag, '"${sha256.convert(bytes)}"', reason: id);
        expect(tag, isNot(conditional), reason: id);
        snapshotTag = tag;
      }
    }
    final json = response.headers.contentType?.mimeType == 'application/json';
    final data = json && bytes.isNotEmpty
        ? jsonDecode(utf8.decode(bytes))
        : null;
    final shape = <String, Object>{'status': code};
    if (code == 409) {
      expect(data, {'error': 'stale'}, reason: id);
      shape['error'] = data['error'];
    }
    if (code == 200) {
      expect(
        response.headers.value('cache-control'),
        contains('no-store'),
        reason: id,
      );
      if (path.startsWith('/api/')) {
        expect(data, isA<Map>(), reason: id);
        shape['keys'] = (data as Map).keys.cast<String>().toList()..sort();
        if (data['error'] is String) shape['error'] = data['error'];
      } else {
        shape['sha256'] = sha256.convert(bytes).toString();
      }
    }
    if (path == '/api/login' && code == 200) {
      final value = response.headers.value('set-cookie')!;
      expect(value, contains('Path=/api; HttpOnly; SameSite=Strict;'));
      cookie = value.split(';').first;
      sid = data['sid'].toString();
    }
    if (path == '/api/account' && code == 200) {
      if (data['signedOut'] == true) {
        expect(response.headers.value('set-cookie'), contains('Max-Age=0'));
        shape['signedOut'] = true;
      } else {
        expect(data['user']['role'], role);
        expect(data['user']['sid'].toString(), sid);
        expect(data.containsKey('audit'), role == 'admin');
        expect(data.containsKey('users'), role == 'admin');
        final sessions = data['sessions'] as List;
        expect(sessions.any((item) => item['id'].toString() == sid), isTrue);
        if (role != 'admin') {
          expect(
            sessions.every((item) => item['name'] == data['user']['name']),
            isTrue,
          );
        }
        shape['identity'] = {
          for (final key in ['name', 'display', 'role', 'enabled', 'projects'])
            key: data['user'][key],
        };
      }
    }
    if (data is Map && data['tasks'] is List && data['user'] is Map) {
      expect(data['user']['role'], role, reason: id);
      if (role != 'admin') {
        expect(
          [for (final p in data['projects']) p['key']],
          [project],
          reason: id,
        );
        for (final key in ['tasks', 'runs', 'milestones']) {
          expect(
            (data[key] as List).every((item) => item['project'] == project),
            isTrue,
            reason: id,
          );
        }
        expect(data.containsKey('monitorAlerts'), isFalse);
      }
      // Compare stable card fields and ordered event data. Row IDs
      // and timestamps belong to their own database and clock.
      shape['cards'] = [
        for (final task in data['tasks'])
          {
            for (final key in [
              'title',
              'project',
              'revision',
              'priority',
              'due',
              'state',
              'archived',
              'category',
              'description',
              'labels',
              'checklist',
              'dependsOn',
              'blocked',
            ])
              key: task[key],
            'events': [
              for (final event in task['events'])
                {'kind': event['kind'], 'message': event['message']},
            ],
          },
      ];
      shape['titles'] = [for (final task in data['tasks']) task['title']]
        ..sort();
    }
    result[id] = shape;
    return data is Map ? data : {};
  }

  try {
    await probe('public', '/api/health', status: 200);
    await probe('public', '/api/status', status: 200);
    await probe('page', '/status', status: 200);
    await probe('asset', '/factory.js', status: 200);
    await probe('no session', '/api/snapshot', status: 401);
    await probe(
      'no session',
      '/api/tasks',
      body: {'project': project, 'title': 'private'},
      status: 401,
    );
    await probe('no pairing', '/api/node', body: {});
    for (final (name, kind) in [
      ('admin', 'admin'),
      ('reviewer', 'operator'),
      ('devfixture', 'developer'),
      ('viewer', 'viewer'),
    ]) {
      role = kind;
      cookie = sid = null;
      await probe(
        'login',
        '/api/login',
        body: {'name': name, 'password': password},
        status: 200,
      );
      if (role == 'admin') {
        await probe(
          'create developer',
          '/api/account',
          body: {
            'action': 'create',
            'name': 'devfixture',
            'role': 'developer',
            'password': password,
            'enabled': true,
            'projects': [project],
          },
          status: 200,
        );
        final seeded = await probe(
          'other scope',
          '/api/tasks',
          body: {'project': 'demoexpenses', 'title': 'excluded'},
          status: 200,
        );
        excludedId =
            (seeded['tasks'] as List).singleWhere(
                  (row) => row['title'] == 'excluded',
                )['id']
                as int;
      }
      await probe('stale', '/api/snapshot', stale: true, status: 401);
      await probe('read', '/api/snapshot', status: 200);
      await probe(
        'unchanged',
        '/api/snapshot',
        conditional: snapshotTag!,
        status: 304,
      );
      await probe(
        'invalid session before cache',
        '/api/snapshot',
        conditional: snapshotTag!,
        stale: true,
        status: 401,
      );
      if (role != 'admin') {
        await probe(
          'excluded card by id',
          '/api/tasks',
          body: {'id': excludedId!, 'revision': 1, 'comment': 'outside scope'},
          status: 403,
        );
      }
      await probe('invalid', '/api/release-build/invalid', status: 403);
      await probe(
        'list',
        '/api/account',
        body: {'action': 'list'},
        status: 200,
      );
      final profile = {'action': 'profile', 'display': '  Prüfer · $name  '};
      await probe(
        'wrong origin',
        '/api/account',
        body: profile,
        validOrigin: false,
        status: 403,
      );
      await probe(
        'wrong content type',
        '/api/account',
        body: profile,
        jsonType: false,
        status: 415,
      );
      await probe(
        'stale profile',
        '/api/account',
        body: profile,
        stale: true,
        status: 401,
      );
      await probe(
        'blank profile',
        '/api/account',
        body: {'action': 'profile', 'display': '   '},
        status: 400,
      );
      final unchanged = await probe(
        'rejected profile',
        '/api/account',
        body: {'action': 'list'},
        status: 200,
      );
      expect(unchanged['user']['display'], isNot('Prüfer · $name'));
      final renamed = await probe(
        'valid profile',
        '/api/account',
        body: profile,
        status: 200,
      );
      expect(renamed['user']['display'], 'Prüfer · $name');
      final persisted = await probe(
        'persisted profile',
        '/api/account',
        body: {'action': 'list'},
        status: 200,
      );
      expect(persisted['user'], renamed['user']);
      await probe('list', '/api/pilots', body: {'action': 'list'});
      await probe(
        'view',
        '/api/github',
        body: {'project': project},
        status: 200,
      );
      await probe(
        'report',
        '/api/analytics',
        body: {'unit': 'month', 'project': project},
        status: 200,
      );
      await probe(
        'query',
        '/api/knowledge',
        body: {'project': project, 'query': 'hello', 'mode': 'literal'},
        status: 200,
      );
      await probe('monitor', '/api/monitor', body: {'action': 'status'});
      await probe(
        'checks',
        '/api/checks',
        body: {'action': 'status', 'key': project},
      );
      await probe(
        'terminal',
        '/api/overview',
        body: {'action': 'cli', 'op': 'list'},
      );
      await probe(
        'backup',
        '/api/overview',
        body: {'action': 'createBackup'},
        status: role == 'admin' ? 200 : 403,
      );
      if (role != 'admin') {
        await probe(
          'other scope',
          '/api/tasks',
          body: {'project': 'demoexpenses', 'title': 'forbidden'},
          status: 403,
        );
        await probe(
          'other scope',
          '/api/github',
          body: {'project': 'demoexpenses'},
          status: 403,
        );
        await probe(
          'other scope',
          '/api/analytics',
          body: {'unit': 'month', 'project': 'demoexpenses'},
          status: 403,
        );
        await probe(
          'other scope',
          '/api/knowledge',
          body: {
            'project': 'demoexpenses',
            'query': 'hello',
            'mode': 'literal',
          },
          status: 403,
        );
      }
      final created = await probe(
        'create',
        '/api/tasks',
        body: {'project': project, 'title': kind},
        status: role == 'viewer' ? 403 : 200,
      );
      if (role != 'viewer') {
        final task = (created['tasks'] as List).singleWhere(
          (r) => r['title'] == role,
        );
        final id = task['id'];
        final snapshot = await probe(
          'new card',
          '/api/snapshot',
          conditional: snapshotTag!,
          status: 200,
        );
        Map card(Map response) =>
            (response['tasks'] as List).singleWhere((r) => r['id'] == id)
                as Map;
        expect(card(snapshot)['revision'], 1);
        await probe(
          'invalid batch',
          '/api/tasks',
          body: {
            'id': id,
            'revision': 1,
            'patch': {'title': 'discard me', 'due': '2027-02-29'},
          },
          status: 400,
        );
        await probe(
          'invalid change was atomic',
          '/api/snapshot',
          conditional: snapshotTag!,
          status: 304,
        );
        final edited = await probe(
          'edit',
          '/api/tasks',
          body: {
            'id': id,
            'revision': 1,
            'patch': {
              'labels': ['UX', 'UX', 'Dart'],
              'priority': 'high',
              'due': '2028-02-29',
              'description': 'Grüße aus Erfurt',
              'category': 'Überprüfung',
              'checklist': [
                {'title': 'Änderung prüfen', 'done': true},
              ],
            },
          },
          status: 200,
        );
        expect(card(edited)['labels'], ['UX', 'Dart']);
        expect(card(edited)['revision'], 2);
        await probe(
          'comment',
          '/api/tasks',
          body: {'id': id, 'revision': 2, 'comment': 'Geprüft ✓'},
          status: 200,
        );
        await probe(
          'lost edit',
          '/api/tasks',
          body: {
            'id': id,
            'revision': 2,
            'patch': {'title': 'lost'},
          },
          status: 409,
        );
        final winner = card(
          await probe(
            'winning changes',
            '/api/snapshot',
            conditional: snapshotTag!,
            status: 200,
          ),
        );
        expect(winner['title'], role);
        expect(winner['revision'], 3);
        expect(winner['events'].first['message'], 'Geprüft ✓');
        expect(winner['events'], hasLength(3));
        expect(winner['checklist'].single['done'], true);
        if (role == 'admin') {
          final saved = await probe(
            'with history',
            '/api/overview',
            body: {'action': 'createBackup'},
            status: 200,
          );
          final name = saved['created'] as String;
          final metadata = (saved['backups'] as List).singleWhere(
            (entry) => entry['file'] == name,
          );
          expect(metadata['eligible'], true);
          final digest = metadata['sha256'] as String;
          final trial = await probe(
            'trial with history',
            '/api/overview',
            body: {'action': 'probeBackup', 'file': name, 'sha256': digest},
            status: 200,
          );
          expect(trial['report']['tasks'], 2);
          expect(trial['report']['comments'], 1);
          if (referenceScratch != null)
            await checkReferenceExport(referenceScratch, name, digest, winner);
        }
        await probe(
          'archive',
          '/api/tasks',
          body: {
            'id': task['id'],
            'revision': winner['revision'],
            'patch': {'archived': true},
          },
          status: role == 'developer' ? 403 : 200,
        );
      }
      await probe(
        'logout',
        '/api/account',
        body: {'action': 'logout'},
        status: 200,
      );
      await probe(
        'revoked',
        '/api/snapshot',
        conditional: snapshotTag!,
        status: 401,
      );
    }
    // Two independent sessions must both expire on password rotation.
    role = 'developer';
    const login = {'name': 'devfixture', 'password': password};
    cookie = sid = null;
    await probe('first device', '/api/login', body: login, status: 200);
    final first = (cookie, sid);
    cookie = sid = null;
    await probe('second device', '/api/login', body: login, status: 200);
    expect(sid, isNot(first.$2));
    const replacement = 'test-only-new-password';
    await probe(
      'wrong current password',
      '/api/account',
      body: {
        'action': 'password',
        'old': 'not-current',
        'password': replacement,
      },
      status: 403,
    );
    final active = await probe(
      'both devices',
      '/api/account',
      body: {'action': 'list'},
      status: 200,
    );
    expect(active['sessions'], hasLength(2));
    await probe(
      'rotate',
      '/api/account',
      body: {'action': 'password', 'old': password, 'password': replacement},
      status: 200,
    );
    await probe('rotating device', '/api/snapshot', status: 401);
    (cookie, sid) = first;
    await probe('other device', '/api/snapshot', status: 401);
    cookie = sid = null;
    await probe('old password', '/api/login', body: login, status: 401);
    await probe(
      'new password',
      '/api/login',
      body: {...login, 'password': replacement},
      status: 200,
    );
    final renewed = await probe(
      'renewed',
      '/api/account',
      body: {'action': 'list'},
      status: 200,
    );
    expect(renewed['sessions'], hasLength(1));
    expect(renewed['user']['display'], 'Prüfer · devfixture');
    await probe(
      'end renewed session',
      '/api/account',
      body: {'action': 'logout'},
      status: 200,
    );
    final inventory = jsonDecode(
      File('../../docs/contracts/surface.json').readAsStringSync(),
    );
    for (final verb in ['get', 'post']) {
      for (final path in inventory[verb]) {
        final target = (path as String)
            .replaceAll('{asset}', 'factory.js')
            .replaceAll('{id}', 'invalid');
        expect(visited, contains('${verb.toUpperCase()} $target'));
      }
    }
    return result;
  } finally {
    client.close(force: true);
  }
}

void main() {
  test(
    'compare HTTP roles and route inventory on isolated boards',
    () async {
      final root = Directory('../..').absolute;
      final temp = await Directory.systemTemp.createTemp('reference-export-');
      addTearDown(() => temp.delete(recursive: true));
      final before = await withReferenceBoard(
        root,
        (port) => exercise(port, referenceScratch: temp),
        scratch: temp,
      );
      final after = await withCompatibilityBoard(root, exercise);
      expect(after.keys, unorderedEquals(before.keys));
      for (final key in before.keys) {
        if (key.endsWith('/api/github view')) {
          // The Python fixture supplies a reduced synthetic issue summary.
          // The Dart fixture exercises GitHubView's full branch metadata.
          final keys = (after[key] as Map)['keys'] as List;
          expect(keys.remove('canonical'), isTrue);
          expect(keys.remove('branch'), isTrue);
        }
      }
      expect(after, before);
      print('${after.length} response contracts matched');
    },
    skip: Platform.environment['COMPARE_BOARD_ROLES'] != '1',
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
