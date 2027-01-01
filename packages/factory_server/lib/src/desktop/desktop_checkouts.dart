part of '../../factory_server.dart';

class DesktopCheckouts {
  DesktopCheckouts(
    this.app, {
    EditorLauncher? editor,
    this.cloneConfig = const {},
  }) : _editor = editor ?? _launchEditor;
  final Dashboard app;
  final EditorLauncher _editor;

  /// Additional Git settings for cloning. Tests redirect GitHub with it.
  final Map<String, String> cloneConfig;
  RowData? _progress;
  Cancellation? _stop;
  Future<void>? scanning;
  bool _cancel = false, _closed = false, _editing = false;
  int? _owner;
  final _rows = <RowData>[];
  String? _failure;

  Future<void> close() async {
    _closed = _cancel = true;
    _stop?.cancel();
    await scanning;
  }

  Stream<Directory> _roots(Directory folder) async* {
    _ensure(p.isAbsolute(folder.path) && folder.existsSync(), 'missing');
    final pending = <(Directory, int)>[
      (Directory(folder.resolveSymbolicLinksSync()), 0),
    ];
    var seen = 0;
    while (pending.isNotEmpty && !_cancel) {
      final (dir, depth) = pending.removeLast();
      _ensure(++seen <= 2000, 'limit');
      if (FileSystemEntity.typeSync(
            p.join(dir.path, '.git'),
            followLinks: false,
          ) !=
          FileSystemEntityType.notFound) {
        yield dir;
        continue;
      }
      if (depth >= 2) continue;
      final children = <Directory>[];
      try {
        await for (final child in dir.list(followLinks: false)) {
          if (_cancel) return;
          final name = p.basename(child.path);
          if (child is! Directory ||
              name.startsWith('.') ||
              ['build', 'node_modules', 'vendor'].contains(name))
            continue;
          if (!p.equals(child.resolveSymbolicLinksSync(), child.path)) continue;
          children.add(child);
          _ensure(pending.length + children.length + seen <= 2000, 'limit');
        }
      } on FileSystemException {
        continue;
      }
      children.sort((a, b) => b.path.compareTo(a.path));
      pending.addAll(children.map((child) => (child, depth + 1)));
    }
  }

  /// Git refuses folders of other users. That is common for folders shared
  /// with a container, so it deserves its own explanation.
  static Future<bool> _foreignOwner(Directory root) async {
    final result = await Process.run(
      Platform.isWindows ? 'git.exe' : 'git',
      ['-C', root.path, 'rev-parse', '--git-dir'],
      environment: {'LC_ALL': 'C', 'GIT_TERMINAL_PROMPT': '0'},
    ).timeout(const Duration(seconds: 5));
    return result.exitCode != 0 &&
        '${result.stderr}'.contains('dubious ownership');
  }

  static Future<(String, Directory)> _identify(
    Map<String, RowData> projects,
    Directory root,
    String? expected,
  ) async {
    _ensure(
      p.isAbsolute(root.path) &&
          root.existsSync() &&
          FileSystemEntity.typeSync(p.join(root.path, '.git')) !=
              FileSystemEntityType.notFound,
      'missing',
    );
    _ensure(_tool(Platform.isWindows ? 'git.exe' : 'git') != null, 'git');
    final String top;
    try {
      top = await _inspectGit(root, ['rev-parse', '--show-toplevel']);
    } on FormatException {
      if (await _foreignOwner(root)) throw const CheckFailure('owner');
      rethrow;
    }
    _ensure(
      p.equals(
        Directory(top).resolveSymbolicLinksSync(),
        root.resolveSymbolicLinksSync(),
      ),
      'missing',
    );
    Future<String> remote(bool push) async {
      final url = await _inspectGit(root, [
        'remote',
        'get-url',
        if (push) '--push',
        '--all',
        'origin',
      ]);
      _ensure(!url.contains(RegExp(r'[\r\n]')), 'origin');
      return url.replaceFirst(RegExp(r'/$'), '');
    }

    final fetch = await remote(false), push = await remote(true);
    final matches = projects.entries.where((entry) {
      final profile = entry.value;
      return profile['available'] != false &&
          profile['type'].startsWith('flutter-') &&
          matchesGitOrigin(fetch, profile['repository']) &&
          matchesGitOrigin(push, profile['repository']);
    }).toList();
    _ensure(
      matches.length == 1 &&
          (expected == null || matches.single.key == expected),
      'origin',
    );
    final profile = matches.single.value;
    try {
      final directory = packageRoot(root, profile);
      final file = File(p.join(directory.path, 'pubspec.yaml'));
      _ensure(
        file.existsSync() &&
            !FileSystemEntity.isLinkSync(file.path) &&
            file.lengthSync() <= 262144,
        'manifest',
      );
      final doc = loadYaml(file.readAsStringSync());
      _ensure(
        doc is Map &&
            doc['name'] == profile['name'] &&
            doc['dependencies'] is Map &&
            doc['dependencies']['flutter'] is Map &&
            doc['dependencies']['flutter']['sdk'] == 'flutter',
        'manifest',
      );
      return (matches.single.key, directory);
    } catch (_) {
      throw const CheckFailure('manifest');
    }
  }

  Future<void> _scan(Map<String, String> links, Directory? folder) async {
    try {
      Future<void> inspect(Directory root, String? expected) async {
        try {
          final (key, dir) = await _identify(
            app.board.projects,
            root,
            expected,
          );
          final row = await LocalWorkspace._flutterStatus(key, root, dir);
          if (!_cancel) _rows.add(row);
        } catch (e) {
          if (e is CheckFailure && e.code == 'git') rethrow;
          if (!_cancel)
            _rows.add({
              'key': expected,
              'path': root.path,
              'error': e is CheckFailure ? e.code : 'unreadable',
            });
        }
      }

      if (folder != null) {
        await for (final dir in _roots(folder)) {
          if (_cancel) break;
          await inspect(dir, null);
        }
      } else {
        for (final e in links.entries) {
          if (_cancel) break;
          await inspect(Directory(e.value), e.key);
        }
      }
    } catch (e) {
      _failure = e is CheckFailure ? e.code : 'unreadable';
    }
  }

  void _start(Map<String, String> links, int sid, [Directory? folder]) {
    _cancel = false;
    _owner = sid;
    _rows.clear();
    _failure = null;
    scanning = _scan(links, folder).whenComplete(() {
      scanning = null;
    });
  }

  void _save(Map<String, String> before, Map<String, String> after) {
    final path = p.join(app.db.file.parent.path, app.linkFile);
    final tmp = File('$path.${_identifier()}')..createSync(exclusive: true);
    try {
      _protect(tmp.path, 0x180);
      tmp.writeAsStringSync(jsonEncode(after), flush: true);
      _ensure(
        !FileSystemEntity.isLinkSync(path) &&
            const MapEquality().equals(app.storedLinks(), before),
        'storage',
      );
      tmp.renameSync(path);
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }

  /// List subfolders for the folder dialog of the web dashboard. It returns
  /// names only and never reads files.
  static Future<RowData> _browse(Object? path) async {
    final home =
        Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    _ensure(path == null || path is String);
    // The Docker image names the folder that keeps projects.
    final projects = Platform.environment['FACTORY_PROJECTS'];
    var dir = Directory(
      path as String? ??
          (projects != null && Directory(projects).existsSync()
              ? projects
              : home ?? ''),
    );
    if (path == null && (!p.isAbsolute(dir.path) || !dir.existsSync()))
      dir = Directory(p.rootPrefix(Directory.current.absolute.path));
    _ensure(p.isAbsolute(dir.path) && dir.existsSync(), 'missing');
    final folders = <String>[];
    var more = false;
    try {
      dir = Directory(dir.resolveSymbolicLinksSync());
      await for (final child in dir.list(followLinks: false)) {
        final name = p.basename(child.path);
        if (child is! Directory || name.startsWith('.')) continue;
        if (folders.length == 1000) {
          more = true;
          break;
        }
        folders.add(name);
      }
    } on FileSystemException {
      throw const CheckFailure('unreadable');
    }
    folders.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final parent = p.dirname(dir.path);
    return {
      'path': dir.path,
      'parent': p.equals(parent, dir.path) ? null : parent,
      'folders': [
        for (final name in folders)
          {'name': name, 'path': p.join(dir.path, name)},
      ],
      'more': more,
    };
  }

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final actor = await identity(), sid = actor['sid'], action = data['action'];
    if (actor['role'] != 'admin' ||
        sid is! int ||
        !app.desktopMode && action == 'open')
      throw const Denied();
    _ensure(app.desktopMode || !app.managedCheckouts, 'managed');
    Future<void> authorize() async {
      final current = await identity();
      if (current['role'] != 'admin' || current['sid'] != sid || _closed)
        throw const Denied();
    }

    _ensure(
      !_closed &&
          !_editing &&
          (scanning == null ||
              _owner == sid && ['status', 'cancel'].contains(action)),
      'busy',
    );
    void idle() => _ensure(
      !app.checks.busy && !app.dependencies.busy && !app.releases.busy,
      'checking',
    );
    _editing = true;
    try {
      if (action == 'browse') {
        final result = await _browse(data['path']);
        await authorize();
        return result;
      }
      final links = app.storedLinks();
      if (action == 'scan' || action == 'refresh') {
        _ensure(action != 'scan' || data['path'] is String);
        _start(links, sid, action == 'scan' ? Directory(data['path']) : null);
      } else if (action == 'cancel') {
        _cancel = true;
        _stop?.cancel();
      } else if (action == 'clone') {
        final key = data['key'], path = data['path'];
        final profile = app.board.projects[key];
        _ensure(key is String && path is String && profile != null);
        _ensure(
          profile!['available'] != false &&
              profile['type'].startsWith('flutter-') &&
              validRepository(profile['repository']),
          'origin',
        );
        _ensure(!links.containsKey(key), 'linked');
        _ensure(_tool(Platform.isWindows ? 'git.exe' : 'git') != null, 'git');
        var parent = Directory(path);
        _ensure(p.isAbsolute(path) && parent.existsSync(), 'missing');
        parent = Directory(parent.resolveSymbolicLinksSync());
        final name = (profile['repository'] as String).split('/').last;
        _ensure(_vacant(p.join(parent.path, name)), 'exists');
        await authorize();
        _cancel = false;
        _owner = sid;
        _rows.clear();
        _failure = null;
        _progress = {'key': key, 'step': 'clone', 'percent': 0};
        final stop = _stop = Cancellation();
        scanning = _clone(key, parent, sid, stop, authorize).whenComplete(() {
          scanning = null;
          _stop = null;
        });
      } else if (['link', 'unlink', 'open'].contains(action)) {
        final key = data['key'];
        _ensure(key is String && key.isNotEmpty);
        final before = Map<String, String>.of(links);
        if (action == 'unlink') {
          links.remove(key);
          await authorize();
          idle();
          _save(before, links);
          _start(links, sid);
        } else {
          if (action == 'link') idle();
          final path = action == 'link' ? data['path'] : links[key];
          _ensure(path is String, 'missing');
          final root = Directory(path);
          final (_, folder) = await _identify(app.board.projects, root, key);
          await authorize();
          if (action == 'link') {
            idle();
            links.removeWhere((_, value) => p.equals(value, path));
            links[key] = root.path;
            _save(before, links);
          } else {
            _ensure(app.storedLinks()[key] == path, 'changed');
            _ensure(_editors.contains(data['editor']), 'editor');
            await _editor(data['editor'], folder, null);
          }
        }
      } else {
        _ensure(action == 'status');
      }
      final active = scanning != null;
      final rows = _owner == sid ? _rows : const <RowData>[];
      return {
        'running': active,
        if (active && _owner == sid) 'clone': _progress,
        'links': links,
        'rows': active ? [] : List.of(rows),
        'count': rows.length,
        'failure': _owner == sid ? _failure : null,
        if (!app.desktopMode) 'tools': app.checks.enabled,
        if (app.flutterMissing) 'flutter': false,
      };
    } on FileSystemException {
      throw const CheckFailure('storage');
    } on FormatException {
      throw const CheckFailure('storage');
    } finally {
      _editing = false;
    }
  }
}
