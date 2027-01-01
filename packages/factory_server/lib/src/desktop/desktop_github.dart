part of '../../factory_server.dart';

typedef DesktopConnection = DesktopClient Function(String? token);

/// Reads the given projects with one GitHub connection. Shared by the desktop
/// catalog and by each GitHub sign-in on the web.
GitHubView _connectedView(
  Map<String, RowData> projects,
  DesktopClient Function() client,
) => GitHubView(
  projects,
  projects.keys,
  {for (final e in projects.entries) e.key: e.value['id'] as int},
  reader: (repo) async {
    final [owner, name] = repo.split('/');
    final raw = await client().api('graphql', {
      'query': summaryQuery.replaceFirst(
        'nameWithOwner',
        'nameWithOwner isFork',
      ),
      'variables': {'owner': owner, 'name': name},
    });
    final entry = raw['data']['repository'];
    if (entry['isFork'] != false || !validGitHubId(entry['databaseId']))
      throw const ProviderProblem('missing');
    return raw;
  },
  resource: (path) => client().api(path),
  countReader: (query) => client().api('graphql', {'query': query}),
);

class DesktopGithub {
  DesktopGithub(
    this.app, {
    TokenStore? vault,
    this.connect = DesktopClient.new,
    this.begin = DeviceLogin.begin,
  }) : vault = vault ?? DesktopVault(app.db.file.parent),
       file = File(p.join(app.db.file.parent.path, 'github-catalog.json')),
       _defaultView = app.github {
    _ensure(app.desktopMode);
    final ids = repositoryIds(app.index.root);
    if (file.existsSync()) {
      try {
        _ensure(
          !FileSystemEntity.isLinkSync(file.path) &&
              file.lengthSync() <= 32 * 1024 * 1024,
          'storage',
        );
        final saved = jsonDecode(file.readAsStringSync()) as RowData;
        final projects = Map<String, RowData>.from(saved['projects']);
        _ensure(
          ['off', 'cli', 'app'].contains(saved['mode']) &&
              saved['auto'] is bool &&
              saved['cache'] is RowData &&
              saved['history'] is List &&
              (saved['history'] as List).every(
                (v) =>
                    v is RowData &&
                    v['status'] is String &&
                    v['time'] is String,
              ),
        );
        final used = <int>{};
        for (final e in projects.entries) {
          final project = e.value;
          final type = project['type'];
          _ensure(
            RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(e.key) &&
                validGitHubId(project['id']) &&
                used.add(project['id']) &&
                (ids[e.key] == null || ids[e.key] == project['id']) &&
                project['repository'] is String &&
                validRepository(project['repository']) &&
                project['name'] is String &&
                type is String &&
                (app.board.projects[e.key]?['type'] == type ||
                    ['flutter-app', 'flutter-package'].contains(type)),
          );
        }
        _data = {
          for (final key in ['mode', 'auto', 'history', 'cache'])
            key: saved[key],
          'projects': projects,
        };
      } catch (_) {
        if (!FileSystemEntity.isLinkSync(file.path)) {
          try {
            final backup = File(
              p.join(file.parent.path, 'github-damaged-${_identifier()}'),
            )..createSync(exclusive: true);
            _protect(backup.path, 0x180);
            file.copySync(backup.path);
            _protect(backup.path, 0x180);
          } on IOException {
            _damaged = true;
          }
        } else {
          _damaged = true;
        }
        _data['history'] = [
          {'time': _reportTime(app.access.now()), 'status': 'damaged'},
        ];
      }
    }
    for (final e in app.board.projects.entries) {
      final id = ids[e.key];
      if (id != null && !_projects.values.any((row) => row['id'] == id)) {
        _projects.putIfAbsent(e.key, () => {...e.value, 'id': id});
      }
    }
    _apply();
  }
  final Dashboard app;
  final File file;
  final GitHubView _defaultView;
  final TokenStore vault;
  final DesktopConnection connect;
  final Future<DeviceLogin> Function(String) begin;
  bool _cancelled = false,
      _started = false,
      _busy = false,
      _closed = false,
      _damaged = false;
  RowData _data = {
    'mode': 'off',
    'auto': false,
    'cache': <String, dynamic>{},
    'projects': <String, RowData>{},
    'history': [],
  };
  Map<String, RowData> get _projects => _data['projects'];
  String get mode => _data['mode'];
  int _current = 0, _total = 0;
  int? _owner;
  DeviceLogin? _device;
  Future<void>? scanning;
  CatalogResult? _outcome;
  String? _failure;

  DesktopClient client() {
    if (mode == 'cli') return connect(null);
    if (mode == 'app') {
      final token = vault.read();
      if (token != null && token.isNotEmpty) return connect(token);
    }
    throw const ProviderProblem('login');
  }

  void _apply() {
    app.board.projects.addAll(_projects);
    app.access.projects.addAll(_projects.keys);
    app.github = mode == 'off'
        ? _defaultView
        : _connectedView(_projects, client);
  }

  void _save(RowData changes) {
    if (_damaged || FileSystemEntity.isLinkSync(file.path))
      throw const ProviderProblem('storage');
    final updated = {..._data, ...changes};
    final tmp = File('${file.path}.${_identifier()}');
    try {
      tmp.createSync(exclusive: true);
      _protect(tmp.path, 0x180);
      final raw = utf8.encode(jsonEncode(updated));
      if (raw.length > 32 * 1024 * 1024) throw const ProviderProblem('storage');
      tmp.writeAsBytesSync(raw, flush: true);
      tmp.renameSync(file.path);
      _data = updated;
    } on IOException {
      throw const ProviderProblem('storage');
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }

  void _start() {
    if (scanning != null || _closed) return;
    _started = true;
    _current = _total = 0;
    _cancelled = false;
    _outcome = null;
    _failure = null;
    void guard() {
      if (_cancelled || _closed) throw const ProviderProblem('cancelled');
    }

    Future<void> scan() async {
      try {
        _outcome = await reconcileGithub(client(), _projects, _data['cache'], (
          index,
          total,
        ) {
          guard();
          _current = index;
          _total = total;
        }, guard: guard);
      } on ProviderProblem catch (e) {
        _failure = e.code;
      } catch (_) {
        _failure = 'incomplete';
      }
    }

    scanning = scan().whenComplete(() {
      scanning = null;
    });
  }

  void collect() {
    if (_closed || scanning != null || (_failure == null && _outcome == null))
      return;
    final outcome = _outcome;
    final when = _reportTime(app.access.now());
    final applied = !_cancelled && outcome != null;
    final entry = {
      'time': when,
      'status': _cancelled ? 'cancelled' : _failure ?? 'ok',
      if (applied) ...outcome.counts,
    };
    final recent = (_data['history'] as List).take(19);
    _outcome = null;
    _failure = null;
    try {
      _save({
        'history': [entry, ...recent],
        if (applied) ...{'projects': outcome.projects, 'cache': outcome.cache},
      });
      if (applied) _apply();
    } on ProviderProblem {
      _data['history'] = [
        {'time': when, 'status': 'storage'},
        ...recent,
      ];
    }
  }

  void onLogin() {
    if (!_started && _data['auto'] == true && mode != 'off') _start();
  }

  Future<void> close() async {
    _closed = _cancelled = true;
    _device = null;
    await scanning;
  }

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final actor = await identity(), sid = actor['sid'], action = data['action'];
    if (actor['role'] != 'admin' || sid is! int) throw const Denied();
    Future<void> authorize() async {
      final current = await identity();
      if (_closed || current['role'] != 'admin' || current['sid'] != sid)
        throw const Denied();
    }

    _ensure(!_busy && !_closed, 'busy');
    _busy = true;
    try {
      if (action == 'cancel') {
        _cancelled = true;
        _device = null;
      }
      collect();
      _ensure(
        scanning == null || ['status', 'cancel'].contains(action),
        'busy',
      );
      switch (action) {
        case 'begin':
          _ensure(mode == 'off', 'busy');
          _ensure(data['client'] is String, 'client');
          final device = await begin((data['client'] as String).trim());
          await authorize();
          _device = device;
          _owner = sid;
        case 'poll':
          final flow = _device;
          if (flow == null || sid != _owner)
            throw const CheckFailure('expired');
          String? token;
          try {
            token = await flow.poll();
          } catch (_) {
            _device = null;
            rethrow;
          }
          if (token != null) {
            _device = null;
            await connect(token).verify();
            await authorize();
            vault.save(token);
            try {
              _save({'mode': 'app', 'auto': true});
            } catch (_) {
              vault.delete();
              rethrow;
            }
            _apply();
            _start();
          }
        case 'cli':
          await connect(null).verify();
          await authorize();
          if (mode == 'app') vault.delete();
          _device = null;
          _save({'mode': 'cli', 'auto': true});
          _apply();
          _start();
        case 'auto':
          _ensure(data['enabled'] is bool);
          _save({'auto': data['enabled']});
        case 'sync':
          _ensure(mode != 'off', 'login');
          _start();
        case 'disconnect':
          if (mode == 'app') vault.delete();
          _device = null;
          _save({'mode': 'off', 'auto': false});
          _apply();
        case 'status':
        case 'cancel':
          break;
        default:
          throw const CheckFailure('invalid');
      }
      await authorize();
      return {
        for (final k in ['mode', 'auto', 'history']) k: _data[k],
        'running': scanning != null,
        'current': _current,
        'total': _total,
        if (_owner == sid && _device != null) ...{
          'code': _device!.code,
          'interval': _device!.interval,
        },
      };
    } on ProviderProblem catch (e) {
      throw CheckFailure(e.code);
    } finally {
      _busy = false;
    }
  }
}
