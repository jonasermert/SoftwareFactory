part of '../factory_server.dart';

class Dashboard {
  Dashboard._(
    this.access,
    this.board,
    this.workers,
    this.runs,
    this.assets,
    this.github,
    this.blueprint,
    this.desktopMode,
    this.dartFactory,
    this.webCheckouts,
    this.managedCheckouts,
    this.index,
    this.shared,
    StarterHost? starterHost,
    this._terminalEnvironment,
    this._checkFactory,
    this._agentFactory,
    this._automationConfig,
    this.container,
  ) : _starterQueue = _StarterQueue(starterHost ?? StarterHost());
  final _StarterQueue _starterQueue;

  /// The published image has Git but no Flutter. Its hints must not ask for
  /// steps that only work on a normal computer.
  final bool container;
  bool get flutterMissing =>
      container &&
      _tool(Platform.isWindows ? 'flutter.bat' : 'flutter') == null;
  GitHubView github;

  /// Present in every installed app. Password sign-in is then closed.
  GithubSignIn? signIn;

  /// A GitHub session reads with its own access. Other sessions keep using
  /// the connection configured on the server.
  GitHubView githubFor(RowData user) => signIn?.view(user['sid']) ?? github;
  DesktopGithub? _catalog;
  DesktopGithub get catalog => _catalog ??= DesktopGithub(this);
  final CheckoutIndex index;
  final Set<String> shared;
  final FlutterChecks Function(Dashboard)? _checkFactory;
  final AgentRuns Function(Dashboard)? _agentFactory;
  late final checks = _checkFactory?.call(this) ?? FlutterChecks(this);
  final AutomationConfig _automationConfig;
  late final _automation = _Automation(this, _automationConfig);
  late final agents = _agentFactory?.call(this) ?? AgentRuns(this);
  late final checkouts = DesktopCheckouts(this);
  late final knowledge = ProjectKnowledge(this);
  late final updates = DesktopUpdates(this);
  late final releases = ReleaseManager(this);
  late final overview = ProjectOverview(this);
  late final dependencies = PackageManager(this);
  late final security = SecurityCenter(this);
  late final operations = Operations(this);
  late final _sampler = _StatusSampler(this);
  void startSampling(int port) => _sampler.start(port);
  late final monitor = FlutterMonitor(this, checks);
  final Map<String, String>? _terminalEnvironment;
  late final terminal = ProjectTerminal(
    this,
    environment: _terminalEnvironment,
  );
  Future<void> close() async {
    await _sampler.close();
    await updates.running;
    await _catalog?.close();
    await signIn?.close();
    await agents.close();
    await checkouts.close();
    await knowledge.close();
    await releases.close();
    await dependencies.close();
    await security.close();
    await overview.running;
    await operations.close();
    await _starterQueue.close();
    await terminal.close();
    await monitor.close();
    await db.close();
  }

  final Map blueprint;
  final bool desktopMode;
  final bool dartFactory;
  final Map<String, String> webCheckouts;

  /// The operator chose the folders. The browser may then not change them.
  final bool managedCheckouts;
  String? _backupDay;
  bool backupWarning = false;
  final Access access;
  final TaskBoard board;
  final List<RowData> workers;
  final Directory runs;
  late final _reports = RunReportCache(runs);
  final Handler? assets;
  BoardStore get db => access.db;

  static Future<Dashboard> open(
    Directory root,
    Directory state, {
    Directory? web,
    Directory? reports,
    GitHubView? gitHubView,
    File? webCheckoutConfig,
    bool desktopMode = false,
    bool dartFactory = true,
    Map<String, String>? terminalEnvironment,
    StarterHost? starterHost,
    FlutterChecks Function(Dashboard)? checkFactory,
    AgentRuns Function(Dashboard)? agentFactory,
    AutomationConfig automation = const AutomationConfig(),
    bool githubSignIn = false,
    bool container = false,
    GithubSignIn Function(Dashboard)? signInFactory,
  }) async {
    final catalog = parseProjectRegistry(
      File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
    );
    final config = loadYaml(
      File(p.join(root.path, 'factory', 'factory.yaml')).readAsStringSync(),
    );
    final workers = <RowData>[];
    for (final dir in Directory(
      p.join(root.path, 'factory', 'workers'),
    ).listSync(followLinks: false).whereType<Directory>()) {
      final file = File(p.join(dir.path, 'worker.md'));
      if (!file.existsSync()) continue;
      final header = loadYaml(
        file.readAsStringSync().replaceAll('\r\n', '\n').split('---\n')[1],
      );
      workers.add({
        'name': p.basename(dir.path),
        'role': header['workerRole'],
        'runner': header['runner'] ?? config['workerDefaults']['runner'],
        'description': header['description'],
      });
    }
    workers.sort((a, b) => a['name'].compareTo(b['name']));
    final handler = web == null
        ? null
        : createStaticHandler(
            web.path,
            defaultDocument: 'index.html',
            serveFilesOutsidePath: false,
          );
    final github =
        gitHubView ??
        GitHubView(
          catalog,
          (Platform.environment['FACTORY_GITHUB'] ?? '')
              .split(',')
              .map((e) => e.trim()),
          repositoryIds(root),
        );
    final webCheckouts = <String, String>{};
    final configPath =
        webCheckoutConfig?.path ??
        Platform.environment['FACTORY_WEB_CHECKOUTS'];
    final managed = !desktopMode && configPath != null && configPath.isNotEmpty;
    if (managed) {
      final links = jsonDecode(File(configPath).readAsStringSync());
      if (links is! RowData)
        throw const FormatException('Invalid FACTORY_WEB_CHECKOUTS');
      for (final entry in links.entries) {
        final path = entry.value;
        // Personal projects join the catalog after someone signs in.
        final known =
            catalog.containsKey(entry.key) ||
            (githubSignIn || signInFactory != null) &&
                RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(entry.key);
        if (!known || path is! String || !p.isAbsolute(path))
          throw const FormatException('Invalid FACTORY_WEB_CHECKOUTS entry');
        final dir = Directory(path);
        webCheckouts[entry.key] = dir.existsSync()
            ? dir.resolveSymbolicLinksSync()
            : p.normalize(path);
      }
    }
    final db = await BoardStore.open(state);
    late final Dashboard app;
    app = Dashboard._(
      Access(db, catalog.keys.toSet()),
      TaskBoard(db, catalog, workers.map((w) => w['name'] as String).toSet()),
      workers,
      reports ?? Directory(p.join(state.path, 'runs')),
      handler,
      github,
      config['blueprint'],
      desktopMode,
      dartFactory,
      Map.unmodifiable(webCheckouts),
      managed,
      CheckoutIndex(root, state, catalog, links: () => app.links()),
      (Platform.environment['FACTORY_KNOWLEDGE'] ?? '')
          .split(',')
          .map((s) => s.trim())
          .where(catalog.containsKey)
          .toSet(),
      starterHost,
      terminalEnvironment,
      checkFactory,
      agentFactory,
      automation,
      container,
    );
    if (signInFactory != null) {
      app.signIn = signInFactory(app);
    } else if (githubSignIn) {
      final client = (Platform.environment['FACTORY_GITHUB_CLIENT_ID'] ?? '')
          .trim();
      app.signIn = GithubSignIn(
        app,
        client.isEmpty ? publicGithubClient : client,
      );
    }
    return app..monitor.resume();
  }

  /// A damaged folder list must not lock the administrator out.
  Set<String> _linkedProjects() {
    try {
      return links().keys.toSet();
    } catch (_) {
      return {};
    }
  }

  Future<RowData> snapshotFor(RowData user) async {
    final admin = user['role'] == 'admin';
    bool visible(String key) =>
        admin ||
        (board.projects.containsKey(key) && user['projects'].contains(key));
    final state = await board.read(user);
    final tasks = state['tasks'] as List;
    final firstRun = tasks.any((t) => t['order'] != null)
        ? null
        : tasks.any((t) => !t['archived'] && t['state'] == 'todo')
        ? 'order'
        : 'task';
    return {
      ...state,
      'agents': workers,
      'user': user,
      if (signIn != null) ...{
        'signIn': 'github',
        'syncing': signIn!.scanning(user['sid']),
      },
      'runs': (await _reports.read())
          .where((row) => visible(row['project']))
          .toList(),
      'projects': [
        for (final entry in board.projects.entries)
          if (visible(entry.key))
            {
              'key': entry.key,
              'directory': entry.value['directory'] ?? '.',
              for (final key in [
                'type',
                'repository',
                'name',
                'available',
                'private',
                'archived',
              ])
                if (entry.value.containsKey(key)) key: entry.value[key],
            },
      ],
      if (admin) ...{
        'firstRun': firstRun,
        if (firstRun != null)
          if (guideHidden) 'guideHidden': true else 'guide': setupGuide(),
        'securityAlerts': security.warnings,
        'monitorAlerts': _alerts(
          db.file.parent,
          desktopMode ? board.projects.keys.toSet() : _linkedProjects(),
          desktopMode,
        ),
      },
    };
  }

  Handler handler(int port) {
    final name = 'factory_$port';
    final allowed = {'127.0.0.1:$port', 'localhost:$port'};
    String cookie(String value) =>
        '$name=$value; Path=/api; HttpOnly; SameSite=Strict; Max-Age=${value.isEmpty ? 0 : sessionLifetime}';
    return (request) async {
      final host = request.headers['host'], route = request.url.path;
      const headers = {
        'content-type': 'application/json',
        'x-content-type-options': 'nosniff',
        'x-frame-options': 'DENY',
        'cache-control': 'no-store',
      };
      Response reply(int code, RowData body, {String? session}) => Response(
        code,
        body: jsonEncode(body),
        headers: {
          ...headers,
          if (session != null) 'set-cookie': cookie(session),
        },
      );
      try {
        final sidecar = _automation.reachable(host, port);
        if (sidecar &&
            request.method == 'GET' &&
            route == 'api/health' &&
            !request.url.hasQuery) {
          _automation.observe(request);
          return reply(200, {'status': 'ok'});
        }
        if ((sidecar || allowed.contains(host)) &&
            route.startsWith('api/n8n/')) {
          final outcome = await _automation.trigger(request);
          return reply(outcome['status'] == 'error' ? 502 : 200, outcome);
        }
        if (!allowed.contains(host)) throw const Denied();
        final get = request.method == 'GET';
        if (!get && request.method != 'POST')
          return reply(405, {'error': 'method'});
        if (!get && request.headers['origin'] != 'http://$host')
          throw const Denied();
        if (get && route == 'api/health') {
          // A tunnel that rewrites the Host header arrives here.
          _automation.observe(request);
          return reply(200, {'status': 'ok'});
        }
        if (get && route == 'api/status')
          return reply(200, await serviceStatus(this, port));
        if (get && !route.startsWith('api/') && assets != null) {
          final response = await assets!(
            route == 'status' ||
                    RegExp(r'^tasks/[1-9][0-9]{0,14}$').hasMatch(route)
                ? Request(
                    'GET',
                    request.requestedUri.replace(path: '/index.html'),
                    headers: request.headers,
                  )
                : request,
          );
          return response.change(
            headers: {
              ...response.headers,
              'x-content-type-options': 'nosniff',
              'x-frame-options': 'DENY',
              'cache-control': 'no-store',
            },
          );
        }
        if (get
            ? route != 'api/snapshot' && !route.startsWith('api/release-build/')
            : (!{
                    if (desktopMode && port == 0) ...[
                      'api/storage',
                      'api/updates',
                    ],
                    if (!desktopMode || port == 0) 'api/checkouts',
                    if (desktopMode && port == 0 || signIn != null)
                      'api/catalog',
                    'api/login',
                    'api/node',
                    'api/tasks',
                    'api/github',
                    'api/automation',
                    'api/analytics',
                    'api/knowledge',
                    'api/checks',
                    'api/agent',
                    'api/monitor',
                    'api/pilots',
                    'api/account',
                    'api/overview',
                  }.contains(route) ||
                  request.url.hasQuery)) {
          return reply(404, {'error': 'unknown'});
        }
        RowData data = {};
        if (!get) {
          if (request.mimeType != 'application/json')
            return reply(415, {'error': 'content-type'});
          final size =
              int.tryParse(request.headers['content-length'] ?? '') ?? 0;
          if (size <= 0 || size > 65536) return reply(413, {'error': 'size'});
          final bytes = <int>[];
          await for (final chunk in request.read()) {
            if (bytes.length + chunk.length > size)
              return reply(413, {'error': 'size'});
            bytes.addAll(chunk);
          }
          _require(bytes.length == size);
          final input = jsonDecode(utf8.decode(bytes));
          if (input is! RowData) throw const FormatException();
          data = input;
          if (route == 'api/node') {
            try {
              return reply(200, await nodeRequest(data));
            } on Denied {
              rethrow;
            } catch (_) {
              throw const Denied();
            }
          }
          if (route == 'api/login' && signIn != null) {
            final result = await signIn!.handle(data);
            return reply(200, result.body, session: result.session);
          }
          if (route == 'api/login') {
            final session = await access.login(data);
            return reply(200, {'sid': session.sid}, session: session.token);
          }
        }
        final tokens = (request.headers['cookie'] ?? '')
            .split(';')
            .map((s) => s.trim())
            .where((s) => s.startsWith('$name='))
            .toList();
        final token = tokens.length == 1
            ? tokens.single.substring(name.length + 1)
            : '';
        final sid = request.headers['x-factory-session'];
        if (route == 'api/automation') {
          return reply(
            200,
            await _automation.panel(
              data,
              () => access.current(token, sid),
              port: port,
            ),
          );
        }
        if (get && route.startsWith('api/release-build/')) {
          try {
            final file = await releases.artifact(
              route.substring('api/release-build/'.length),
              await access.current(token, sid),
            );
            if ((await access.current(token, sid))['role'] != 'admin')
              throw const Denied();
            return Response.ok(
              file.openRead(),
              headers: {
                ...headers,
                'content-type': 'application/octet-stream',
                'content-disposition':
                    'attachment; filename="${p.basename(file.path)}"',
                'content-length': file.lengthSync().toString(),
                'cache-control': 'private, no-store',
              },
            );
          } catch (_) {
            throw const Denied();
          }
        }
        if (route == 'api/overview' &&
            _releaseActions.contains(data['action'])) {
          return reply(
            200,
            await releases.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/account') {
          final result = await access.account(token, sid, data);
          if ([
            'logout',
            'revoke',
            'password',
            'update',
          ].contains(data['action'])) {
            await terminal._serial(() => terminal._sweep());
            await signIn?.prune();
          }
          return reply(200, {
            ...result,
            if (signIn != null && result['user'] != null) 'signIn': 'github',
          }, session: result['signedOut'] == true ? '' : null);
        }
        if (route == 'api/overview' &&
            [
              'packages',
              'preparePackage',
              'packageStatus',
              'applyPackage',
              'cancelPackage',
            ].contains(data['action'])) {
          return reply(
            200,
            await dependencies.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/overview' &&
            [
              'security',
              'securityStatus',
              'securityRefresh',
            ].contains(data['action'])) {
          return reply(
            200,
            security.handle(data, await access.current(token, sid)),
          );
        }
        if (route == 'api/overview' &&
            ['refresh', 'quality', 'status'].contains(data['action'])) {
          return reply(
            200,
            await db.transaction(
              () async =>
                  overview.handle(data, await access.current(token, sid)),
            ),
          );
        }
        if (route == 'api/overview' && data['action'] == 'setupCheck') {
          _require(_keys(data, {'action'}));
          final result = await setupCheck(await access.current(token, sid));
          if ((await access.current(token, sid))['role'] != 'admin')
            throw const Denied();
          return reply(200, result);
        }
        if (route == 'api/overview' && data['action'] == 'guide') {
          return reply(
            200,
            changeGuide(data, await access.current(token, sid)),
          );
        }
        if (route == 'api/overview' && data['action'] == 'operations') {
          return reply(
            200,
            await operations.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/overview' && data['action'] == 'cli') {
          return reply(
            200,
            await terminal.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/pilots') {
          return reply(
            200,
            await Pilot(this).panel(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/monitor') {
          return reply(
            200,
            await monitor.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/updates') {
          return reply(
            200,
            await updates.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/catalog') {
          return reply(
            200,
            signIn != null
                ? await signIn!.catalog(data, await access.current(token, sid))
                : await catalog.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/checkouts') {
          return reply(
            200,
            await checkouts.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/checks' ||
            (route == 'api/overview' && data['action'] == 'open')) {
          return reply(
            200,
            await checks.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/agent') {
          return reply(
            200,
            await agents.handle(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/knowledge') {
          final key = data['project'];
          Future<RowData> authorize() async {
            final actor = await access.current(token, sid);
            if (key is! String ||
                !_keys(data, {'project', 'query', 'mode'}) &&
                    !_keys(data, {'project', 'action'}))
              throw const FormatException();
            if (actor['role'] != 'admin' &&
                (!actor['projects'].contains(key) ||
                    !board.projects.containsKey(key)))
              throw const Denied();
            if (!board.projects.containsKey(key)) throw const FormatException();
            return actor;
          }

          final actor = await authorize();
          if (data.containsKey('action'))
            return reply(200, await knowledge.change(data, authorize));
          final result = await knowledge.search(
            key,
            data['query'],
            data['mode'],
            admin: actor['role'] == 'admin',
          );
          if ((await authorize())['sid'] != actor['sid']) throw const Denied();
          return reply(200, result);
        }
        if (route == 'api/analytics') {
          final user = await access.current(token, sid);
          final catalog = board.projects.keys.toSet();
          final allowed = user['role'] == 'admin'
              ? null
              : catalog.intersection(
                  (user['projects'] as List).cast<String>().toSet(),
                );
          final key = data['project'];
          _require(
            _keys(data, {'unit', 'project'}) &&
                data['unit'] is String &&
                (key == null || key is String),
          );
          if (key != null && allowed != null && !allowed.contains(key))
            throw const Denied();
          final report = analyzeRuns(
            runs,
            catalog: catalog,
            workers: board.agents,
            allowed: allowed,
            unit: data['unit'],
            project: key,
          );
          return reply(200, {'report': report, 'csv': analyticsCsv(report)});
        }
        if (route == 'api/github') {
          return reply(
            200,
            await githubRequest(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/overview' &&
            [
              'orderRead',
              'orderPreview',
              'orderExport',
            ].contains(data['action'])) {
          return reply(
            200,
            await orderRequest(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/overview' &&
            ['approvals', 'decide'].contains(data['action'])) {
          return reply(
            200,
            await approvals(data, () => access.current(token, sid)),
          );
        }
        if (route == 'api/storage' || route == 'api/overview') {
          final storage = route == 'api/storage';
          try {
            final result = await db.write(() async {
              final actor = await access.current(token, sid);
              if (actor['role'] != 'admin') throw const Denied();
              if (storage) return desktopStorage(data, actor);
              if (['acceptance', 'importAcceptance'].contains(data['action']))
                return acceptance(data, actor);
              if (![
                'createBackup',
                'backups',
                'probeBackup',
              ].contains(data['action']))
                throw const Denied(404, 'unknown');
              return backupRequest(data, actor);
            });
            if (result['signedOut'] == true) {
              board.unavailable.clear();
              _backupDay = null;
              await signIn?.prune();
            }
            return reply(
              200,
              result,
              session: result['signedOut'] == true ? '' : null,
            );
          } on Denied {
            rethrow;
          } catch (_) {
            return storage
                ? reply(400, {'error': 'invalid'})
                : reply(200, {
                    'error': data['action'] == 'probeBackup'
                        ? 'backup-invalid'
                        : 'backup-unavailable',
                  });
          }
        }
        Future<RowData> load() async {
          final user = await access.current(token, sid);
          if (!get) await board.change(data, user);
          return snapshotFor(user);
        }

        final result = get ? await db.transaction(load) : await db.write(load);
        if (get && desktopMode && port == 0) {
          await daily();
          if (result['user']?['role'] == 'admin') _catalog?.onLogin();
        }
        final payload = _canonical(result, compact: true);
        final tag = '"${_digest(payload)}"';
        final unchanged =
            get &&
            (request.headers['if-none-match'] ?? '')
                .split(',')
                .any((val) => val.trim() == tag);
        return Response(
          unchanged ? 304 : 200,
          body: unchanged ? null : payload,
          headers: {
            ...headers,
            'etag': tag,
            'cache-control': 'private, no-store',
          },
        );
      } on CheckFailure catch (error) {
        return reply(200, {'error': error.code});
      } on Denied catch (error) {
        return reply(error.status, {
          'error': error.reason,
          if (error.status == 401 && route == 'api/snapshot') ...{
            'localTools': desktopMode && port == 0,
            if (signIn != null) 'signIn': 'github',
          },
        });
      } on sql.SqliteException {
        return reply(503, {'error': 'temporarily unavailable'});
      } on FileSystemException {
        return reply(503, {'error': 'temporarily unavailable'});
      } on FormatException {
        return reply(400, {'error': 'invalid'});
      } on StackOverflowError {
        return reply(400, {'error': 'invalid'});
      } catch (_) {
        return reply(500, {'error': 'unavailable'});
      }
    };
  }
}
