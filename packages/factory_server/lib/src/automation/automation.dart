part of '../../factory_server.dart';

/// The dashboard receives only a digest. The bearer secret lives in n8n.
class AutomationConfig {
  const AutomationConfig({
    this.project = '',
    this.digest = '',
    this.commit = '',
    this.compose = false,
    this.host = '',
    this.github = const {},
    this.reader = readGitHub,
    this.probe = probeAutomation,
  });
  factory AutomationConfig.environment(Map<String, String> env) =>
      AutomationConfig(
        project: env['FACTORY_N8N_PROJECT'] ?? '',
        digest: env['FACTORY_N8N_SHA256'] ?? '',
        commit: env['FACTORY_N8N_COMMIT'] ?? '',
        compose: env['FACTORY_N8N_COMPOSE'] == '1',
        host: _publicHost(env['FACTORY_N8N_HOST'] ?? ''),
        github: {
          for (final key in (env['FACTORY_GITHUB'] ?? '').split(','))
            if (key.trim().isNotEmpty) key.trim(),
        },
      );
  final String project, digest, commit;
  final bool compose;

  /// Public name of a tunnel for n8n Cloud. It reaches the health probe and the
  /// automation routes only, never the dashboard.
  final String host;

  /// Personal projects that the token or CLI of the server may read.
  final Set<String> github;
  final GitHubReader reader;
  final AutomationProbe probe;

  static String _publicHost(String value) {
    final host = value.trim().toLowerCase();
    if (host.isEmpty) return '';
    if (host.length > 253 ||
        !RegExp(
          r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]*[a-z0-9]$',
        ).hasMatch(host))
      throw const FormatException(
        'FACTORY_N8N_HOST needs a public host name without https:// or a path',
      );
    return host;
  }
}

const _jobs = [
  'issues',
  'pulls',
  'quality',
  'dependencies',
  'release',
  'agents',
  'notifications',
];

class _Automation {
  _Automation(this.app, this.config);
  final Dashboard app;
  final AutomationConfig config;
  final _running = <(String, String)>{};
  final _tokenViews = <String, GitHubView>{};
  late final access = _AutomationAccess(
    File(p.join(app.db.file.parent.path, 'n8n.json')),
  );
  String? _rejected, _proof;
  bool _proven = false;

  /// A signed-in administrator is preferred. Their token does not survive a
  /// restart, so scheduled work falls back to the connection of the server.
  GitHubView _github(String key) {
    final project = app.board.projects[key];
    if (app.github.enabled(key) ||
        !config.github.contains(key) ||
        _digestOf(key) == null ||
        project == null)
      return app.github;
    return _tokenViews[key] ??= GitHubView({key: project}, [key], {
      if (project['id'] case final int id) key: id,
    }, reader: config.reader);
  }

  bool _managed(String key) =>
      key == config.project && _automationDigest.hasMatch(config.digest);

  /// The key set on the server wins over one created in the dashboard.
  String? _digestOf(String key) {
    final project = app.board.projects[key];
    if (app.desktopMode || project == null) return null;
    if (_managed(key)) return config.digest;
    final saved = access.keys[key];
    // A key follows its repository, not a name that was given away again.
    if (saved == null ||
        saved['repository'] != null && saved['repository'] != project['id'])
      return null;
    return saved['digest'] as String;
  }

  String get _host => config.host.isNotEmpty ? config.host : access.host;

  /// Names that only reach the health probe and the automation routes.
  bool reachable(String? host, int port) =>
      !app.desktopMode &&
      host != null &&
      (config.compose && host == 'dashboard:$port' ||
          _host.isNotEmpty && host.toLowerCase() == _host);

  void observe(Request request) {
    final proof = _proof;
    if (proof != null && request.headers['x-factory-probe'] == proof)
      _proven = true;
  }

  Future<RowData> trigger(Request request) async {
    final job = request.url.pathSegments.last;
    final token = request.headers['x-factory-automation'] ?? '';
    if (app.desktopMode ||
        request.method != 'POST' ||
        request.url.hasQuery ||
        !_jobs.contains(job) ||
        request.url.path != 'api/n8n/$job' ||
        request.headers.containsKey('origin') ||
        request.headers.containsKey('cookie') ||
        request.headers.containsKey('transfer-encoding') ||
        (request.headers['content-length'] ?? '0') != '0') {
      throw const Denied();
    }
    String? project;
    if (_automationDigest.hasMatch(token)) {
      final digest = utf8.encode(_digest(token));
      for (final key in {config.project, ...access.keys.keys}) {
        final expected = _digestOf(key);
        if (expected != null && _equal(digest, utf8.encode(expected)))
          project ??= key;
      }
    }
    if (project == null) {
      _rejected = DateTime.now().toUtc().toIso8601String();
      throw const Denied();
    }
    final result = await _run(project, job, machine: true);
    // Keep even task IDs and worker names inside the authenticated dashboard.
    return _projectFields(result, [
      'job',
      'status',
      'count',
      'time',
      'changed',
    ]);
  }

  /// Asks the public address the way n8n Cloud does.
  Future<String> _checkAddress() async {
    final host = _host;
    if (host.isEmpty || _proof != null) throw const Denied(409, 'busy');
    final proof = _proof = _identifier();
    _proven = false;
    try {
      final health = await config.probe(Uri.https(host, '/api/health'), proof);
      if (health.status == 403) return 'host';
      if (health.status != 200 || !_proven) return 'other';
      final page = await config.probe(Uri.https(host, '/'), proof);
      return page.status == 403 ? 'ok' : 'open';
    } on Exception {
      return 'unreachable';
    } finally {
      _proof = null;
    }
  }

  RowData _accessFor(String key, int port, RowData? seen) {
    final saved = access.keys[key];
    final active = _digestOf(key) != null, managed = _managed(key);
    final host = _host;
    final rejected = _rejected;
    final since = [
      if (!managed && active) saved!['created'] as String,
      if (seen != null) seen['time'] as String,
    ];
    return {
      'managed': managed,
      if (active && !managed) 'created': saved!['created'],
      if (active && seen != null) 'seen': seen['time'],
      if (rejected != null && since.every((t) => t.compareTo(rejected) < 0))
        'rejected': rejected,
      'host': host,
      'hostManaged': config.host.isNotEmpty,
      'address': host.isNotEmpty
          ? 'https://$host'
          : config.compose
          ? 'http://dashboard:$port'
          : 'http://127.0.0.1:$port',
      'projects': [
        for (final name in {config.project, ...access.keys.keys})
          if (_digestOf(name) != null) name,
      ],
    };
  }

  Future<RowData> panel(
    RowData input,
    Future<RowData> Function() identity, {
    int port = 0,
  }) async {
    final user = await identity();
    if (user['role'] != 'admin') throw const Denied();
    Future<void> verify() async {
      final current = await identity();
      if (current['role'] != 'admin' || current['sid'] != user['sid'])
        throw const Denied();
    }

    final key = input['project'];
    _require(key is String && app.board.projects.containsKey(key));
    final records = _Records(app.db, key);
    String? secret, checked;
    if (input['action'] == 'run') {
      _require(
        _keys(input, {'project', 'action', 'job'}) &&
            _jobs.contains(input['job']),
      );
      await _run(key, input['job'], machine: false, verify: verify);
    } else if (input['action'] == 'read') {
      _require(
        _keys(input, {'project', 'action', 'id'}) && input['id'] is String,
      );
      await app.db.write(() async {
        await verify();
        final row = await records.get('automation', input['id']);
        if (row == null || row['job'] != 'notifications') throw const Denied();
        final seen = {...row, 'read': true};
        await records.save('automation', input['id'], seen);
        final latest = await records.get('automationLast', 'notifications');
        if (latest?['id'] == input['id']) {
          await records.save('automationLast', 'notifications', seen);
        }
      });
    } else if (input['action'] == 'key' || input['action'] == 'revoke') {
      _require(_keys(input, {'project', 'action'}));
      if (app.desktopMode || _managed(key)) throw const Denied(409, 'managed');
      final create = input['action'] == 'key';
      if (create)
        secret = _random(32)
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
      await app.db.write(() async {
        await verify();
        await app.db.customStatement(
          "DELETE FROM operations WHERE project=? AND kind='automationSeen'",
          [key],
        );
        await app.db.audit(
          user['name'],
          create ? 'n8n.key' : 'n8n.revoke',
          key,
        );
        final next = {...access.keys}..remove(key);
        if (create)
          next[key] = {
            'digest': _digest(secret!),
            'created': DateTime.now().toUtc().toIso8601String(),
            'repository': app.board.projects[key]!['id'],
          };
        access.save(keys: next);
      });
    } else if (input['action'] == 'address') {
      _require(
        _keys(input, {'project', 'action', 'host'}) && input['host'] is String,
      );
      if (app.desktopMode || config.host.isNotEmpty)
        throw const Denied(409, 'managed');
      final host = AutomationConfig._publicHost(
        (input['host'] as String)
            .trim()
            .replaceFirst(RegExp('^https://', caseSensitive: false), '')
            .replaceFirst(RegExp(r'/$'), ''),
      );
      await app.db.write(() async {
        await verify();
        await app.db.audit(user['name'], 'n8n.address', host);
        access.save(host: host);
      });
    } else if (input['action'] == 'check') {
      _require(_keys(input, {'project', 'action'}));
      if (app.desktopMode) throw const Denied(409, 'managed');
      checked = await _checkAddress();
    } else {
      _require(
        _keys(input, {'project', 'action'}) && input['action'] == 'list',
      );
    }
    final seen = await records.get('automationSeen', 'n8n');
    final rows = await records.all('automation');
    await verify();
    return {
      'connected': _digestOf(key) != null,
      'desktop': app.desktopMode,
      if (!app.desktopMode) 'access': _accessFor(key, port, seen),
      // Shown once. Only the digest stays on the server.
      if (secret != null) 'key': secret,
      if (checked != null) 'check': checked,
      'jobs': _jobs,
      'runs': rows,
    };
  }

  Future<RowData> _run(
    String key,
    String job, {
    required bool machine,
    Future<void> Function()? verify,
  }) async {
    if (!_running.add((key, job))) throw const Denied(409, 'busy');
    try {
      final store = _Records(app.db, key);
      RowData result;
      try {
        result = await _evaluate(key, job, machine, store);
      } catch (_) {
        result = _result(
          'error',
          'Evaluation failed. Check project access and local evidence.',
        );
      }
      final fingerprint = _digest(jsonEncode(result));
      return await app.db.write(() async {
        await verify?.call();
        final previous = await store.get('automationLast', job);
        final changed = previous?['fingerprint'] != fingerprint;
        final row = <String, dynamic>{
          ...result,
          'job': job,
          'source': machine ? 'n8n' : 'Dashboard',
          'time': DateTime.now().toUtc().toIso8601String(),
          'changed': changed,
          'fingerprint': fingerprint,
          'id': changed ? _identifier() : previous!['id'],
          'read': changed ? false : previous!['read'] == true,
        };
        await store.save('automationLast', job, row);
        if (machine)
          await store.save('automationSeen', 'n8n', {'time': row['time']});
        // A repeated poll refreshes the same item and moves it to the front.
        await app.db.customStatement(
          "INSERT OR REPLACE INTO operations(project,kind,id,body) VALUES(?,'automation',?,?)",
          [key, row['id'], jsonEncode(row)],
        );
        await app.db.customStatement(
          "DELETE FROM operations WHERE project=? AND kind='automation' AND rowid NOT IN "
          "(SELECT rowid FROM operations WHERE project=? AND kind='automation' ORDER BY rowid DESC LIMIT 50)",
          [key, key],
        );
        return row;
      });
    } finally {
      _running.remove((key, job));
    }
  }

  RowData _result(
    String status,
    String message, [
    List<String> items = const [],
  ]) => {
    'status': status,
    'message': message,
    'count': items.length,
    'items': items.take(20).toList(),
  };

  Future<RowData> _evaluate(
    String key,
    String job,
    bool machine,
    _Records store,
  ) async {
    switch (job) {
      case 'issues':
      case 'pulls':
        final github = _github(key);
        final view = await github.get(key);
        if (view['status'] != 'ok' ||
            github != _github(key) ||
            !validGitHubId(view['repositoryId']) ||
            view['repository'] != app.board.projects[key]?['repository']) {
          return _result(
            'blocked',
            'Enable a verified GitHub connection and refresh the project.',
          );
        }
        final linked = await app.db.rows(
          'SELECT number FROM issue_links WHERE repository_id=?',
          [view['repositoryId']],
        );
        final numbers = linked.map((r) => r['number']).toSet();
        final items = <String>[];
        for (final row in view[job]) {
          if (row['state'] != 'OPEN') continue;
          final n = row['number'];
          if (job == 'issues') {
            if (!numbers.contains(n)) items.add('#$n · review import');
          } else if (row['draft'] != true && row['review'] != 'APPROVED') {
            items.add('#$n · ${row["review"]} · ${row["sha"].substring(0, 8)}');
          }
        }
        return _result(
          items.isEmpty ? 'ok' : 'review',
          job == 'issues'
              ? 'Unlinked issues in the latest GitHub page'
              : 'Pull requests awaiting review or changes',
          items,
        );
      case 'agents':
        final tasks = await app.board.graph();
        final queue = tasks.values
            .where(
              (t) =>
                  t['project'] == key &&
                  t['state'] == 'todo' &&
                  !t['archived'] &&
                  !t['blocked'],
            )
            .toList();
        const priority = ['critical', 'high', 'normal', 'low'];
        queue.sort((a, b) {
          final rank = priority
              .indexOf(a['priority'])
              .compareTo(priority.indexOf(b['priority']));
          return rank != 0 ? rank : (a['id'] as int).compareTo(b['id']);
        });
        String assignee(RowData task) =>
            task['agent'] == '' ? 'foreman' : task['agent'] as String;
        final busy = tasks.values
            .where(
              (t) =>
                  t['project'] == key &&
                  t['state'] == 'doing' &&
                  !t['archived'],
            )
            .map(assignee)
            .toSet();
        final routes = <String>[];
        for (final task in queue) {
          final agent = assignee(task);
          if (app.board.agents.contains(agent) && busy.add(agent)) {
            routes.add('#${task["id"]} · $agent · ${task["priority"]}');
          }
        }
        return _result(
          routes.isEmpty ? 'ok' : 'review',
          'Next unblocked handoff per available worker',
          routes,
        );
      case 'notifications':
        final rows = await store.all('automationLast');
        final alerts = [
          for (final row in rows)
            if (row['job'] != 'notifications' && row['status'] != 'ok')
              '${row["job"]} · ${row["status"]} · ${row["message"]} (${row["count"]})',
        ];
        return {
          ..._result(
            alerts.isEmpty ? 'ok' : 'review',
            alerts.isEmpty ? 'No pending alerts' : 'Local inbox',
            alerts,
          ),
          'sources': [
            for (final row in rows)
              if (row['job'] != 'notifications' && row['status'] != 'ok')
                row['id'],
          ],
        };
      case 'release':
        final build = app.releases.history(key).firstOrNull;
        if (build == null || build['state'] != 'ready')
          return _result('blocked', 'No ready local release candidate.');
        final head = await app.inspectFlutter(key);
        if (head['changes'] != 0 || head['commit'] != build['head'])
          return _result(
            'blocked',
            'Candidate differs from the clean checkout.',
          );
        final proof = await app.releases._verifiedProof(build);
        if (proof['missing'].isNotEmpty)
          return _result('blocked', 'Incomplete artifact metadata.');
        return _result(
          'review',
          'Verified artifact. Review publication in Releases.',
          [build['tag'], build['head']],
        );
      case 'quality':
      case 'dependencies':
        return _checks(key, job, machine);
      default:
        throw const FormatException();
    }
  }

  Future<RowData> _checks(String key, String job, bool machine) async {
    if (!app.links().containsKey(key))
      return _result('blocked', 'Link a trusted Flutter checkout.');
    final head = await app.inspectFlutter(key);
    final sha = head['commit'];
    if (head['changes'] != 0)
      return _result(
        'blocked',
        'Clean the checkout before checking this revision.',
      );
    // The reviewed commit belongs to the project named next to it.
    final execute =
        machine && key == config.project && config.commit.isNotEmpty;
    if (execute &&
        (!app.checks.enabled ||
            config.commit != sha ||
            !RegExp(r'^[0-9a-f]{40}$').hasMatch(config.commit))) {
      return _result(
        'blocked',
        'Check the approved revision and Flutter tool settings.',
      );
    }
    final modes = job == 'quality' ? ['analyze', 'test'] : ['outdated'];
    final items = <String>[];
    for (final mode in modes) {
      RowData? row;
      if (execute) {
        await app.checks.start(
          key,
          mode,
          head['directory'],
          trigger: 'n8n',
          expected: (head['branch'], sha),
          authorize: () async {
            final current = await app.inspectFlutter(key);
            _ensure(
              current['changes'] == 0 &&
                  current['commit'] == sha &&
                  current['branch'] == head['branch'] &&
                  current['directory'] == head['directory'],
              'changed',
            );
          },
        );
        row = await app.checks.running;
      } else {
        row = app.checks
            .summaries({key})
            .firstWhereOrNull(
              (v) =>
                  v['mode'] == mode &&
                  v['commit'] == sha &&
                  v['branch'] == head['branch'] &&
                  v['changes'] == 0 &&
                  v['directory'] == head['directory'],
            );
      }
      if (row == null)
        return _result(
          'blocked',
          'Missing $mode evidence for the current revision.',
        );
      if (row['status'] != 'passed')
        return _result('error', 'Flutter $mode did not pass.');
      if (mode == 'outdated') {
        for (final package in row['packages']) {
          items.add(
            '${package["name"]} · ${package["current"]} → ${package["latest"]}',
          );
        }
      }
    }
    final after = await app.inspectFlutter(key);
    if (after['commit'] != sha ||
        after['branch'] != head['branch'] ||
        after['changes'] != 0 ||
        after['directory'] != head['directory']) {
      return _result('blocked', 'Checkout changed during verification.');
    }
    return _result(
      items.isEmpty ? 'ok' : 'review',
      job == 'quality'
          ? 'Analysis and tests passed for ${sha.substring(0, 8)}.'
          : 'Package updates for ${sha.substring(0, 8)}',
      items,
    );
  }
}
