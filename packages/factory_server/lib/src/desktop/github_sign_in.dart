part of '../../factory_server.dart';

class _SignInFlow {
  _SignInFlow(this.device, this.expires);
  final DeviceLogin device;
  final int expires;
  bool busy = false;
}

/// One signed-in browser or desktop window. The access token stays inside the
/// client and never reaches the disk, a response or a log.
class _GithubSession {
  _GithubSession(this.id, this.account, this.client, this.view);
  final int id;
  final String account;
  final DesktopClient client;
  GitHubView view;
}

class _ProjectScan {
  Future<void>? running;
  bool cancelled = false;
  int current = 0, total = 0;
}

/// GitHub device sign-in. It needs only a public client ID, no secret and no
/// callback URL. Everyone can sign in and works with their own Flutter
/// projects and those of their organizations. The bundled catalog only contributes details for repositories
/// that the signed-in person owns.
class GithubSignIn {
  GithubSignIn(
    this.app,
    this.client, {
    this.connect = DesktopClient.new,
    this.begin = DeviceLogin.begin,
  }) : _fallback = app.github,
       _templates = {...app.board.projects} {
    app.board.projects.clear();
    app.access.projects.clear();
    _load();
    // An operator names this project for n8n before anyone has signed in.
    final automated = app._automationConfig.project;
    if (_templates[automated] case final project?) {
      app.board.projects.putIfAbsent(automated, () => project);
      app.access.projects.add(automated);
    }
  }
  final Dashboard app;
  final String client;
  final DesktopConnection connect;
  final Future<DeviceLogin> Function(String) begin;
  final GitHubView _fallback;
  final Map<String, RowData> _templates;
  static const _limit = 20, _lifetime = 900;
  final _flows = <String, _SignInFlow>{};
  final _sessions = <int, _GithubSession>{};
  final _scans = <int, _ProjectScan>{};

  /// GitHub ID to project keys, manifest cache and recent results.
  final _people = <String, RowData>{};
  bool _closed = false;

  File get file =>
      File(p.join(app.db.file.parent.path, 'github-projects.json'));

  GitHubView? view(Object? sid) => _sessions[sid]?.view;
  String? gitAuthorization(int sid) => _sessions[sid]?.client.gitAuthorization;
  DesktopClient? clientOf(int sid) => _sessions[sid]?.client;
  bool scanning(Object? sid) => _scans[_sessions[sid]?.id]?.running != null;

  /// Projects registered for a person carry their repository ID.
  bool _claimed(String key) => app.board.projects[key]?['id'] != null;

  /// Any active connection may read the public release list.
  DesktopClient connection() =>
      _sessions.values.lastOrNull?.client ??
      (throw const ProviderProblem('login'));

  /// Resolves when no project scan is running.
  Future<void> idle() async {
    await Future.wait([
      for (final scan in _scans.values)
        if (scan.running case final job?) job,
    ]);
  }

  /// Tokens do not survive a restart, so their sessions end with it.
  Future<void> start() =>
      app.db.write(() => app.db.customStatement('DELETE FROM sessions'));

  Future<void> close() async {
    _closed = true;
    _flows.clear();
    for (final scan in _scans.values) {
      scan.cancelled = true;
    }
    await idle();
    _sessions.clear();
  }

  Future<void> prune() async {
    if (_sessions.isEmpty) return;
    final active = {
      for (final row in await app.db.rows(
        'SELECT id FROM sessions WHERE expires>?',
        [app.access.now()],
      ))
        row['id'],
    };
    _sessions.removeWhere((sid, _) => !active.contains(sid));
    if (!_sessions.values.any((s) => identical(s.view, app.github)))
      app.github = _fallback;
  }

  Future<({RowData body, String? session})> handle(RowData data) async {
    try {
      switch (data['action']) {
        case 'begin':
          _require(_keys(data, {'action'}));
          final device = await begin(client);
          final time = app.access.now();
          _flows.removeWhere((_, flow) => flow.expires <= time);
          while (_flows.length >= _limit) {
            _flows.remove(_flows.keys.first);
          }
          final id = base64Url.encode(_random(32)).replaceAll('=', '');
          _flows[id] = _SignInFlow(device, time + _lifetime);
          return (
            body: <String, dynamic>{
              'flow': id,
              'code': device.code,
              'interval': device.interval,
            },
            session: null,
          );
        case 'poll':
          _require(_keys(data, {'action', 'flow'}) && data['flow'] is String);
          return await _poll(data['flow'] as String);
        default:
          // Includes a username and password. That way in is closed.
          throw const Denied(401, 'github-required');
      }
    } on ProviderProblem catch (error) {
      throw Denied(error.code == 'limited' ? 429 : 401, 'github-${error.code}');
    }
  }

  Future<({RowData body, String? session})> _poll(String id) async {
    final flow = _flows[id];
    if (flow == null || flow.expires <= app.access.now()) {
      _flows.remove(id);
      throw const ProviderProblem('expired');
    }
    String? token;
    if (!flow.busy) {
      flow.busy = true;
      try {
        token = await flow.device.poll();
      } on ProviderProblem catch (error) {
        // A lost connection does not invalidate the code on GitHub.
        if (!['network', 'limited'].contains(error.code)) {
          _flows.remove(id);
          rethrow;
        }
      } finally {
        flow.busy = false;
      }
    }
    if (token == null) {
      return (
        body: <String, dynamic>{
          'pending': true,
          'interval': flow.device.interval,
        },
        session: null,
      );
    }
    _flows.remove(id);
    final session = await _complete(token);
    return (
      body: <String, dynamic>{'sid': session.sid},
      session: session.token,
    );
  }

  Future<({String token, int sid})> _complete(String token) async {
    final github = connect(token);
    final who = await github.api('user');
    final id = who is Map ? who['id'] : null,
        login = who is Map ? who['login'] : null;
    if (!validGitHubId(id) || login is! String || !githubLogin.hasMatch(login))
      throw const ProviderProblem('incomplete');
    final refusal = await app.access.githubRefusal(id as int, login);
    if (refusal != null) {
      await app.db.write(() => app.db.audit('?', 'login.failed'));
      throw Denied(401, refusal);
    }
    await prune();
    final session = await app.access.githubSession(id, login);
    _sessions[session.sid] = _GithubSession(
      id,
      session.name,
      github,
      _view(id, github),
    );
    await _publish(id, session.name);
    // Known projects are available now. New ones follow without blocking.
    _scan(id, login, session.name, github);
    return (token: session.token, sid: session.sid);
  }

  Map<String, RowData> _projectsOf(int id) => {
    for (final key in (_people['$id']?['keys'] as List? ?? []).cast<String>())
      if (app.board.projects[key] case final project?) key: project,
  };

  Iterable<int> _others(int id, String key) => [
    for (final entry in _people.entries)
      if (entry.key != '$id' &&
          (entry.value['keys'] as List? ?? []).contains(key))
        int.parse(entry.key),
  ];

  /// Members of an organization share a project and its tasks. Personal
  /// projects are never shared, not even after a transfer.
  String? _teamProject(RowData found) {
    String owner(RowData row) =>
        '${row['repository']}'.split('/').first.toLowerCase();
    if (found['organization'] != true) return null;
    for (final entry in app.board.projects.entries) {
      final row = entry.value;
      if (row['id'] == found['id'] &&
          row['organization'] == true &&
          owner(row) == owner(found))
        return entry.key;
    }
    return null;
  }

  GitHubView _view(int id, DesktopClient github) => _connectedView({
    for (final entry in _projectsOf(id).entries)
      if (entry.value['available'] != false) entry.key: entry.value,
  }, () => github);

  /// Grants the account exactly the projects of this person.
  Future<void> _publish(int id, String account) => app.db.write(() async {
    await app.db.customStatement(
      "UPDATE accounts SET projects=? WHERE name=? AND role<>'admin'",
      [jsonEncode(_projectsOf(id).keys.toList()..sort()), account],
    );
    // Background checks and releases follow the administrator's connection.
    final admin = (await app.db.rows(
      "SELECT 1 FROM accounts WHERE name=? AND role='admin'",
      [account],
    )).isNotEmpty;
    if (!admin) return;
    for (final session in _sessions.values) {
      if (session.id == id) app.github = session.view;
    }
  });

  void _scan(int id, String login, String account, DesktopClient github) {
    final scan = _scans.putIfAbsent(id, _ProjectScan.new);
    if (scan.running != null || _closed) return;
    scan
      ..cancelled = false
      ..current = 0
      ..total = 0;
    void guard() {
      if (scan.cancelled) throw const ProviderProblem('cancelled');
    }

    Future<void> run() async {
      var result = <String, dynamic>{};
      try {
        final previous = _projectsOf(id);
        final known = {for (final row in previous.values) row['id']};
        final ids = repositoryIds(app.index.root);
        for (final entry in _templates.entries) {
          final repository = ids[entry.key];
          final owner = '${entry.value['repository']}'.split('/').first;
          if (repository != null &&
              owner.toLowerCase() == login.toLowerCase() &&
              !known.contains(repository) &&
              !_claimed(entry.key))
            previous[entry.key] = {...entry.value, 'id': repository};
        }
        final saved = _projectsOf(id).keys.toSet();
        final outcome = await reconcileGithub(
          github,
          previous,
          (_people['$id']?['cache'] as Map?)?.cast<String, dynamic>() ?? {},
          (index, total) {
            guard();
            scan
              ..current = index
              ..total = total;
          },
          guard: guard,
          taken: (key) =>
              app.board.projects.containsKey(key) ||
              _templates.containsKey(key),
        );
        guard();
        final projects = <String, RowData>{};
        final withdrawn = <int>{};
        for (final entry in outcome.projects.entries) {
          final known = saved.contains(entry.key);
          if (!known && entry.value['available'] != true) continue;
          final others = _others(id, entry.key);
          // Only this person lost access. The team keeps its project.
          if (known && entry.value['available'] != true && others.isNotEmpty)
            continue;
          if (!known) {
            if (_teamProject(entry.value) case final team?) {
              // Nobody had access anymore. Earlier members do not get it back
              // through this person, only through their own scan.
              if (app.board.projects[team]!['available'] != true) {
                for (final other in _others(id, team)) {
                  (_people['$other']!['keys'] as List).remove(team);
                  withdrawn.add(other);
                }
              }
              projects[team] = entry.value;
              continue;
            }
          }
          // Another person's scan may have taken a new key in the meantime.
          var key = entry.key;
          while (!known && _claimed(key)) {
            key = key == entry.key ? 'gh-${entry.value['id']}' : 'gh-$key';
          }
          projects[key] = entry.value;
        }
        app.board.projects.addAll(projects);
        app.access.projects.addAll(projects.keys);
        _people['$id'] = {
          ...?_people['$id'],
          'keys': projects.keys.toList(),
          'cache': outcome.cache,
        };
        for (final person in {id, ...withdrawn}) {
          for (final session in _sessions.values) {
            if (session.id == person)
              session.view = _view(person, session.client);
          }
        }
        await _publish(id, account);
        for (final person in withdrawn) {
          if (await app.access.githubAccount(person) case final name?)
            await _publish(person, name);
        }
        result = {
          ...outcome.counts,
          'missing': projects.values
              .where((row) => row['available'] != true)
              .length,
          'status': 'ok',
        };
      } on ProviderProblem catch (error) {
        result = {'status': error.code};
      } catch (_) {
        result = {'status': 'incomplete'};
      }
      final person = _people['$id'] ??= <String, dynamic>{};
      person['history'] = [
        {'time': _reportTime(app.access.now()), ...result},
        ...(person['history'] as List? ?? []).take(19),
      ];
      try {
        _save();
      } on ProviderProblem catch (error) {
        (person['history'] as List).first['status'] = error.code;
      }
    }

    scan.running = run().whenComplete(() {
      scan.running = null;
    });
  }

  /// Every person controls and sees only the sync of their own account.
  Future<RowData> catalog(RowData data, RowData actor) async {
    final session = _sessions[actor['sid']];
    if (session == null) throw const Denied(401, 'login');
    _require(_keys(data, {'action'}));
    switch (data['action']) {
      case 'status':
        break;
      case 'sync':
        try {
          _scan(
            session.id,
            await session.client.verify(),
            session.account,
            session.client,
          );
        } on ProviderProblem catch (error) {
          throw CheckFailure(error.code);
        }
      case 'cancel':
        _scans[session.id]?.cancelled = true;
      default:
        throw const CheckFailure('invalid');
    }
    final scan = _scans[session.id];
    return {
      'mode': 'github',
      'auto': true,
      'history': _people['${session.id}']?['history'] ?? [],
      'running': scan?.running != null,
      'current': scan?.current ?? 0,
      'total': scan?.total ?? 0,
    };
  }

  void _load() {
    if (!file.existsSync() || FileSystemEntity.isLinkSync(file.path)) return;
    try {
      if (file.lengthSync() > 32 * 1024 * 1024) return;
      final saved = jsonDecode(file.readAsStringSync()) as RowData;
      for (final entry in (saved['projects'] as RowData).entries) {
        final row = entry.value;
        if (row is! RowData ||
            !RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(entry.key) ||
            row['type'] is! String ||
            row['name'] is! String ||
            !validGitHubId(row['id']) ||
            row['repository'] is! String ||
            !validRepository(row['repository']))
          continue;
        app.board.projects[entry.key] = row;
        app.access.projects.add(entry.key);
      }
      for (final entry in (saved['people'] as RowData).entries) {
        final row = entry.value as RowData;
        if ((row['keys'] as List? ?? []).every((key) => key is String))
          _people[entry.key] = row;
      }
    } on FormatException {
      // The next sign-in reads the projects again.
    } on TypeError {
      // The next sign-in reads the projects again.
    }
  }

  void _save() {
    if (FileSystemEntity.isLinkSync(file.path))
      throw const ProviderProblem('storage');
    final tmp = File('${file.path}.${_identifier()}');
    try {
      tmp.createSync(exclusive: true);
      _protect(tmp.path, 0x180);
      tmp.writeAsStringSync(
        jsonEncode({'projects': app.board.projects, 'people': _people}),
        flush: true,
      );
      tmp.renameSync(file.path);
    } on IOException {
      throw const ProviderProblem('storage');
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }
}
