import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/desktop_provider.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart' show Handler, Request;
import 'package:test/test.dart';

RowData repository(
  int id,
  String name, {
  String owner = 'mira-dev',
  bool? push,
}) => {
  'id': id,
  'name': name,
  'fork': false,
  'private': true,
  'archived': false,
  'default_branch': 'main',
  'pushed_at': 'today',
  'owner': {'login': owner, 'type': push == null ? 'User' : 'Organization'},
  if (push != null) 'permissions': {'push': push},
};

/// Every repository is a Flutter app unless its name starts with "docs".
class FakeGithub extends DesktopClient {
  FakeGithub(this.id, this.login, this.repositories) : super('synthetic-token');
  final int id;
  final String login;
  final List<RowData> repositories;
  final calls = <String>[];
  @override
  Future<dynamic> api(String path, [Map? graph]) async {
    calls.add(path);
    if (path == 'user') return {'id': id, 'login': login};
    if (path.startsWith('user/repos?')) return repositories;
    if (path.contains('/git/trees/'))
      return {
        'truncated': false,
        'tree': [
          if (!path.contains('/docs'))
            for (final name in ['pubspec.yaml', 'lib/main.dart'])
              {'path': name, 'type': 'blob', 'sha': 'a' * 40},
        ],
      };
    if (path.contains('/git/blobs/'))
      return {
        'sha': 'a' * 40,
        'encoding': 'base64',
        'content': base64Encode(
          utf8.encode('name: demo\ndependencies: {flutter: {sdk: flutter}}\n'),
        ),
      };
    if (path == 'graphql') {
      final {'owner': owner, 'name': name} = graph!['variables'] as Map;
      final row = repositories.singleWhere((r) => r['name'] == name);
      return {
        'data': {
          'repository': {
            'databaseId': row['id'],
            'nameWithOwner': '$owner/$name',
            'isFork': false,
            'defaultBranchRef': null,
            'pullRequests': {'nodes': []},
            'issues': {'nodes': []},
          },
        },
      };
    }
    throw StateError('Unexpected resource');
  }
}

void main() {
  const password = 'only for the sign-in test';
  final notes = repository(9001, 'Private_Notes');
  late Directory state;
  late Dashboard app;
  late Handler handler;
  late FakeGithub github;
  late Map<String, dynamic> answer;
  late int now;
  String? cookie;

  Future<void> open({File? webCheckouts}) async {
    app = await Dashboard.open(
      Directory('../..'),
      state,
      webCheckoutConfig: webCheckouts,
      signInFactory: (app) => GithubSignIn(
        app,
        'Iv1.synthetic',
        connect: (token) {
          expect(token, 'synthetic-token');
          return github;
        },
        begin: (client) => DeviceLogin.begin(
          client,
          now: () => now,
          send: (uri, form) async {
            expect(form, isNot(contains('client_secret')));
            return uri.path == '/login/device/code'
                ? {
                    'device_code': 'synthetic-device',
                    'user_code': 'ABCD-1234',
                    'verification_uri': deviceUrl,
                    'interval': 5,
                    'expires_in': 900,
                  }
                : answer;
          },
        ),
      ),
    );
    handler = app.handler(0);
  }

  setUp(() async {
    state = Directory.systemTemp.createTempSync('github-sign-in-');
    now = 0;
    cookie = null;
    answer = {'access_token': 'synthetic-token'};
    github = FakeGithub(7, 'Mira-Dev', [notes, repository(9002, 'docs')]);
    await open();
  });
  tearDown(() async {
    await app.close();
    state.deleteSync(recursive: true);
  });

  Future<RowData> send(String route, {RowData? body, int status = 200}) async {
    final bytes = body == null ? null : utf8.encode(jsonEncode(body));
    final response = await handler(
      Request(
        body == null ? 'GET' : 'POST',
        Uri.parse('http://127.0.0.1:0/api/$route'),
        headers: {
          'host': '127.0.0.1:0',
          'origin': 'http://127.0.0.1:0',
          if (cookie != null) 'cookie': cookie!,
          if (bytes != null) ...{
            'content-type': 'application/json',
            'content-length': '${bytes.length}',
          },
        },
        body: bytes,
      ),
    );
    final text = await response.readAsString();
    expect(response.statusCode, status, reason: '$route $text');
    cookie = response.headers['set-cookie']?.split(';').first ?? cookie;
    return jsonDecode(text);
  }

  Future<RowData> signIn({int status = 200}) async {
    cookie = null;
    final flow = await send('login', body: {'action': 'begin'});
    expect(flow['code'], 'ABCD-1234');
    now += 6;
    final result = await send(
      'login',
      body: {'action': 'poll', 'flow': flow['flow']},
      status: status,
    );
    await app.signIn!.idle();
    return result;
  }

  Future<List<Object?>> keys() async => [
    for (final row in (await send('snapshot'))['projects']) row['key'],
  ];

  test('anyone signs in and manages only their own Flutter projects', () async {
    final before = await send('snapshot', status: 401);
    expect(before['error'], 'setup');
    expect(before['signIn'], 'github');
    expect((await signIn())['sid'], isA<int>());
    final board = await send('snapshot');
    expect(board['signIn'], 'github');
    expect(board['syncing'], isFalse);
    expect(board['user'], containsPair('name', 'mira-dev'));
    expect(board['user'], containsPair('github', 'mira-dev'));
    expect(board['user'], containsPair('role', 'admin'));
    // Neither the bundled catalog nor the documentation repository shows up.
    final project = (board['projects'] as List).single;
    expect(project, containsPair('key', 'private-notes'));
    expect(project, containsPair('repository', 'mira-dev/Private_Notes'));
    expect(project, containsPair('type', 'flutter-app'));
    github.calls.clear();
    final view = await send('github', body: {'project': 'private-notes'});
    expect(view['status'], 'ok');
    expect(github.calls, ['graphql']);
    final sync = await send('catalog', body: {'action': 'status'});
    expect(sync['mode'], 'github');
    expect(sync['history'].single, containsPair('status', 'ok'));
    final sid = board['user']['sid'];
    expect(app.signIn!.view(sid), isNotNull);
    expect(
      app.signIn!.gitAuthorization(sid),
      'Basic ${base64Encode(utf8.encode('x-access-token:synthetic-token'))}',
    );
    expect(app.signIn!.gitAuthorization(sid + 1), isNull);
    await send('account', body: {'action': 'logout'});
    expect(app.signIn!.view(sid), isNull);
    expect(app.signIn!.gitAuthorization(sid), isNull);
    for (final file in state.listSync().whereType<File>()) {
      expect(
        latin1.decode(file.readAsBytesSync()),
        isNot(contains('synthetic-token')),
        reason: p.basename(file.path),
      );
    }
  });

  test('a second person gets a separate project list', () async {
    await signIn();
    await send('tasks', body: {'project': 'private-notes', 'title': 'Mine'});
    github = FakeGithub(8, 'octocat', [
      repository(9101, 'Private_Notes', owner: 'octocat'),
      repository(9102, 'Shop', owner: 'octocat'),
    ]);
    await signIn();
    final board = await send('snapshot');
    expect(board['user'], containsPair('role', 'developer'));
    expect(board['tasks'], isEmpty);
    expect(await keys(), unorderedEquals(['gh-9101', 'shop']));
    await send('github', body: {'project': 'private-notes'}, status: 403);
    expect(
      (await send('github', body: {'project': 'gh-9101'}))['repository'],
      'octocat/Private_Notes',
    );
    await send('tasks', body: {'project': 'shop', 'title': 'Theirs'});
    expect((await send('snapshot'))['tasks'], hasLength(1));
  });

  test('members share organization projects while GitHub lets them', () async {
    final team = repository(9201, 'Team_App', owner: 'studio', push: true);
    final mira = [
      notes,
      team,
      repository(9202, 'Read_Only', owner: 'studio', push: false),
      repository(9203, 'Invited', owner: 'lee'),
    ];
    Future<void> as(int id, String login, List<RowData> rows) async {
      github = FakeGithub(id, login, rows);
      await signIn();
    }

    Future<void> asMira(List<RowData> rows) => as(7, 'mira-dev', rows);
    Future<List<Object?>> tasks() async => [
      for (final row in (await send('snapshot'))['tasks']) row['title'],
    ];

    await asMira(mira);
    expect(
      github.calls,
      contains(contains('affiliation=owner,organization_member&')),
    );
    expect(await keys(), unorderedEquals(['private-notes', 'team-app']));
    // Same repository, same board. The personal project stays private.
    await as(8, 'octocat', [team]);
    expect(await keys(), ['team-app']);
    await send('tasks', body: {'project': 'team-app', 'title': 'Shared'});
    // One member leaves. The project and the task stay with the others.
    await as(8, 'octocat', []);
    expect(await keys(), isEmpty);
    expect(await tasks(), isEmpty);
    expect(app.board.projects['team-app']!['available'], isTrue);
    await as(8, 'octocat', [team]);
    expect(await tasks(), ['Shared']);
    // The last member loses access. Someone else brings the project back, but
    // not for the previous member.
    await as(8, 'octocat', []);
    await as(9, 'lee', [team]);
    final lee = cookie;
    await as(9, 'lee', []);
    await asMira([notes]);
    expect(app.board.projects['team-app']!['available'], isFalse);
    cookie = lee;
    expect(await keys(), isEmpty);
    await as(9, 'lee', [team]);
    expect(await tasks(), ['Shared']);
    await asMira([notes]);
    final stored = await app.db.rows('SELECT name,projects FROM accounts');
    expect(
      {for (final row in stored) row['name']: row['projects']},
      {'mira-dev': anything, 'octocat': '[]', 'lee': '["team-app"]'},
    );
    // A repository of the same name in another organization is not shared.
    await as(8, 'octocat', [
      repository(9201, 'Team_App', owner: 'other-studio', push: true),
    ]);
    expect(await keys(), ['gh-9201']);
  });

  test('bundled details apply only to the owner of that repository', () async {
    final id = repositoryIds(Directory('../..'))['softwarefactory']!;
    github = FakeGithub(1001, 'jonasermert', [
      repository(id, 'softwarefactory', owner: 'jonasermert'),
    ]);
    await signIn();
    expect(await keys(), ['softwarefactory']);
    expect(app.board.projects['softwarefactory']!['type'], 'warp-factory');
  });

  test('nobody\'s projects ship with the factory', () {
    final found = <String>{};
    for (final folder in ['config', 'factory', 'campaigns']) {
      for (final file in Directory(
        '../../$folder',
      ).listSync(recursive: true).whereType<File>())
        found.addAll(
          RegExp(r'jonasermert/[\w.-]+', caseSensitive: false)
              .allMatches(latin1.decode(file.readAsBytesSync()))
              .map((m) => m[0]!.toLowerCase().replaceAll(RegExp(r'\.$'), '')),
        );
    }
    // The address of the project itself stays.
    expect(found, {'jonasermert/softwarefactory'});
    final catalog = parseProjectRegistry(
      File('../../config/projects.yaml').readAsStringSync(),
    );
    expect(
      {
        for (final row in catalog.entries)
          if (row.key != 'softwarefactory')
            '${row.value['repository']}'.split('/').first,
      },
      {'sample_apps'},
    );
  });

  test('server folders can belong to a personal project', () async {
    await app.close();
    final config = File(p.join(state.path, 'links.json'))
      ..writeAsStringSync(jsonEncode({'private-notes': state.path}));
    await open(webCheckouts: config);
    expect(app.links(), isEmpty);
    await signIn();
    expect(app.links().keys, ['private-notes']);
    await app.close();
    config.writeAsStringSync(jsonEncode({'../notes': state.path}));
    await expectLater(open(webCheckouts: config), throwsFormatException);
    config.writeAsStringSync('{}');
    await open(webCheckouts: config);
  });

  test('wait for confirmation, then reject a denied or used code', () async {
    final flow = await send('login', body: {'action': 'begin'});
    final poll = {'action': 'poll', 'flow': flow['flow']};
    expect(await send('login', body: poll), containsPair('pending', true));
    now += 6;
    answer = {'error': 'authorization_pending'};
    expect(await send('login', body: poll), containsPair('pending', true));
    now += 6;
    answer = {'error': 'access_denied'};
    expect(await send('login', body: poll, status: 401), {
      'error': 'github-denied',
    });
    expect(await send('login', body: poll, status: 401), {
      'error': 'github-expired',
    });
    expect(await app.access.empty, isTrue);
  });

  test('a profile with passwords must be linked in the terminal', () async {
    await app.access.bootstrap('admin', password);
    expect(
      await send(
        'login',
        body: {'name': 'admin', 'password': password},
        status: 401,
      ),
      {'error': 'github-required'},
    );
    // A matching account name alone must not grant access.
    github = FakeGithub(9, 'admin', []);
    expect(await signIn(status: 401), {'error': 'github-legacy'});
    expect(await app.access.linkGithub('admin', 'Mira-Dev'), isFalse);
    // Now sign-up is open, but the local name still belongs to its owner.
    await signIn();
    expect((await send('snapshot'))['user']['name'], 'gh-9');
    github = FakeGithub(7, 'mira-dev', [notes]);
    await signIn();
    final user = (await send('snapshot'))['user'];
    expect(user, containsPair('name', 'admin'));
    expect(user, containsPair('role', 'admin'));
    await expectLater(
      app.access.login({'name': 'admin', 'password': password}),
      throwsA(isA<Denied>()),
    );
  });

  test('accounts follow the GitHub ID, not the login', () async {
    await signIn();
    github = FakeGithub(21, 'lee', []);
    await signIn();
    github = FakeGithub(21, 'lee-new', []);
    await signIn();
    expect((await send('snapshot'))['user']['name'], 'lee');
    // The old login now belongs to somebody else.
    github = FakeGithub(22, 'lee', []);
    await signIn();
    expect((await send('snapshot'))['user']['name'], 'gh-22');
    // Backups validate these exact lengths.
    final rows = await app.db.rows('SELECT * FROM accounts');
    expect(rows, hasLength(3));
    for (final row in rows) {
      expect(row['salt'], hasLength(16));
      expect(row['verifier'], hasLength(64));
    }
    github = FakeGithub(7, 'mira-dev', [notes]);
    await signIn();
    await send(
      'account',
      body: {
        'action': 'update',
        'name': 'lee',
        'role': 'developer',
        'enabled': false,
        'projects': [],
      },
    );
    github = FakeGithub(21, 'lee-new', []);
    expect(await signIn(status: 401), {'error': 'github-disabled'});
  });

  test('project keys survive a restart, sessions do not', () async {
    await signIn();
    await send(
      'tasks',
      body: {'project': 'private-notes', 'title': 'Write tests'},
    );
    await app.close();
    await open();
    expect(app.board.projects['private-notes']!['id'], 9001);
    await app.signIn!.start();
    expect((await send('snapshot', status: 401))['error'], 'login');
    github = FakeGithub(7, 'mira-dev', [repository(9001, 'Notes')]);
    await signIn();
    final board = await send('snapshot');
    expect(board['tasks'].single['project'], 'private-notes');
    expect(
      board['projects'].single,
      containsPair('repository', 'mira-dev/Notes'),
    );
  });
}
