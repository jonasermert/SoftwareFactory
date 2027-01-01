part of '../../factory_server.dart';

bool _accessPath(String name, int mode) {
  if (Platform.isWindows) {
    final fn = ffi.DynamicLibrary.open('ucrtbase.dll')
        .lookupFunction<
          ffi.Int32 Function(ffi.Pointer<Utf16>, ffi.Int32),
          int Function(ffi.Pointer<Utf16>, int)
        >('_waccess');
    final path = name.toNativeUtf16();
    try {
      return fn(path, mode) == 0;
    } finally {
      malloc.free(path);
    }
  }
  final fn = ffi.DynamicLibrary.process()
      .lookupFunction<
        ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Int32),
        int Function(ffi.Pointer<Utf8>, int)
      >('access');
  final path = name.toNativeUtf8();
  try {
    return fn(path, mode) == 0;
  } finally {
    malloc.free(path);
  }
}

bool _writeProbe(Directory folder) {
  if (FileSystemEntity.isLinkSync(folder.path)) return false;
  final probe = File(p.join(folder.path, '.factory-probe-${_identifier()}'))
    ..createSync(exclusive: true);
  try {
    probe.writeAsStringSync('ok', flush: true);
    return true;
  } finally {
    probe.deleteSync();
  }
}

bool _matchingSdk(String root) {
  final path = _tool(Platform.isWindows ? 'flutter.bat' : 'flutter');
  if (path == null) return false;
  final found = File(path).parent.parent.path;
  if (p.equals(found, Directory(root).resolveSymbolicLinksSync())) return true;
  String read(String folder) {
    final file = File(p.join(folder, 'bin', 'cache', 'flutter.version.json'));
    _ensure(file.lengthSync() <= 65536);
    final version =
        jsonDecode(file.readAsStringSync())['frameworkVersion'] as String;
    _ensure(version.trim().isNotEmpty);
    return version;
  }

  return read(found) == read(root);
}

Future<(int, bool)> cacheSize(Directory dir, {int limit = 20000}) async {
  var size = 0;
  await for (final entity in dir.list(recursive: true, followLinks: false)) {
    if (--limit < 0) return (size, false);
    if (entity is File) size += entity.lengthSync();
  }
  return (size, true);
}

Future<RowData> _cacheProbe(Map<String, String> env) async {
  var ok = false;
  String note;
  try {
    final path = env['PUB_CACHE'];
    final fallback = Platform.isWindows
        ? p.join(env['LOCALAPPDATA'] ?? '', 'Pub', 'Cache')
        : p.join(env['HOME'] ?? '', '.pub-cache');
    final dir = Directory(p.join(_present(path) ? path! : fallback, 'hosted'));
    if (!p.isAbsolute(dir.path) ||
        !dir.existsSync() ||
        FileSystemEntity.isLinkSync(dir.path)) {
      note = 'No local hosted cache found. Check PUB_CACHE and run flutter pub get in the project.';
    } else {
      final (size, complete) = await cacheSize(dir);
      ok = size > 0;
      note =
          "Hosted cache · ${complete ? '' : 'mindestens '}$size Bytes. Check project dependencies with flutter pub get.";
    }
  } catch (_) {
    note = 'Cache not readable. Check access rights and PUB_CACHE.';
  }
  return {
    'id': 'pubCache',
    'name': 'Package cache',
    'state': ok ? 'ok' : 'optional',
    'next': note,
  };
}

extension SetupCheck on Dashboard {
  Future<RowData> setupCheck(RowData actor) async {
    if (actor['role'] != 'admin') throw const Denied();
    final list = <RowData>[], env = Platform.environment, state = index.state;
    void add(
      String key,
      String name,
      bool Function() test,
      String success,
      String remedy, {
      bool required = false,
    }) {
      var ok = false;
      try {
        ok = test();
      } catch (_) {}
      list.add({
        'id': key,
        'name': name,
        'state': ok
            ? 'ok'
            : required
            ? 'blocked'
            : 'optional',
        'next': ok ? success : remedy,
      });
    }

    add(
      'profile',
      'Data folders',
      () => _writeProbe(state),
      'The profile can store files.',
      'Check write rights and free memory in the data folder, then test again.',
      required: true,
    );
    add(
      'board',
      'Task database',
      () {
        final file = db.file;
        if (FileSystemEntity.isLinkSync(file.path)) return false;
        final reader = sql.sqlite3.open(file.path, mode: sql.OpenMode.readOnly);
        try {
          reader.execute('PRAGMA trusted_schema=OFF');
          reader.execute('PRAGMA busy_timeout=1000');
          reader.select('SELECT id FROM tasks LIMIT 1');
          return _accessPath(file.path, 2);
        } finally {
          reader.close();
        }
      },
      'Task table readable and database file writable.',
      'Check the SQLite file access rights and the last backup.',
      required: true,
    );
    add(
      'reports',
      'Run reports',
      () {
        runs.listSync(followLinks: false);
        return true;
      },
      'Report folder readable. New test reports appear in the course of.',
      'Create or readily integrate the report folder for the course.',
    );
    if (desktopMode) {
      add(
        'backup',
        'Local backups',
        () {
          final backups = Directory(p.join(state.path, 'backups'));
          return backups.existsSync()
              ? _writeProbe(backups)
              : _accessPath(state.path, 2);
        },
        'Manage backups under data & backups.',
        'Check write privileges in the Windows Profile backup folder.',
      );
    }
    Map<String, String>? roots;
    try {
      roots = links();
    } catch (_) {}
    final paths = roots?.values.toList() ?? [];
    if (desktopMode || checks.enabled || paths.isNotEmpty || roots == null) {
      add(
        'checkout',
        'Checkouts',
        () =>
            paths.isNotEmpty &&
            paths.every((path) => Directory(path).existsSync()),
        'Reachable assigned folders. Check the git stand before the start.',
        desktopMode
            ? 'Under projects → Working copies check the assignments.'
            : !managedCheckouts
            ? 'Open Projects → Checkouts and check the connected folders.'
            : 'The assignments in FACTORY_WEB_CHECKOUTS And then check the folders.',
      );
      add(
        'git',
        'Git',
        () => _tool(Platform.isWindows ? 'git.exe' : 'git') != null,
        'Git is available for local projects.',
        'Deploy Git in the host’s PATH and restart the factory.',
      );
    }
    if (checks.enabled) {
      add(
        'flutter',
        'Flutter SDK',
        () => _tool(Platform.isWindows ? 'flutter.bat' : 'flutter') != null,
        'Flutter is found. Check dependencies before the first test.',
        'For Flutter tests, check the SDK-bin folder in the host’s PATH and restart the factory.',
      );
    }
    if (paths.isNotEmpty) {
      add(
        'checkoutWrite',
        'Writing rights of projects',
        () =>
            paths.every((v) => Directory(v).existsSync() && _accessPath(v, 2)),
        'The associated folders report write access.',
        'Check the writing rights and write-protected integrations of working copies.',
      );
    }
    if (checks.enabled) {
      if (_present(env['FLUTTER_ROOT']))
        add(
          'sdkMatch',
          'Flutter versions',
          () => _matchingSdk(env['FLUTTER_ROOT']!),
          'PATH and FLUTTER_ROOT reference the same SDK or the same Flutter version.',
          'PATH and FLUTTER_ROOT pointing to different or unexplained versions. Both are based on the same SDK.',
        );
      list.add(await _cacheProbe(env));
    }
    if (_present(env['FACTORY_CLI']) || env.containsKey('FACTORY_CLI_SHA256')) {
      final valid = await terminal._binary() != null;
      add(
        'cliBinary',
        'project CLI',
        () => valid,
        env.containsKey('FACTORY_CLI_SHA256')
            ? 'Program file and stored checksum match.'
            : 'Program file found. No checksum.',
        'Absolute Path, Right of Execution and FACTORY_CLI_SHA256 check.',
      );
    }
    final provider = File(p.join(state.path, 'github-catalog.json'));
    var cli = false;
    if (desktopMode &&
        provider.existsSync() &&
        !FileSystemEntity.isLinkSync(provider.path)) {
      try {
        cli =
            provider.lengthSync() <= 262144 &&
            jsonDecode(provider.readAsStringSync())['mode'] == 'cli';
      } catch (_) {}
    }
    final remote = !desktopMode && board.projects.keys.any(github.enabled);
    final token = env['FACTORY_GITHUB_TOKEN_FILE'];
    if (cli || remote && !_present(token)) {
      add(
        'gh',
        'GitHub CLI',
        () => _tool(Platform.isWindows ? 'gh.exe' : 'gh') != null,
        'The CLI is findable. The notification was not examined.',
        'Check for the GitHub view gh in PATH. The local work remains available.',
      );
    } else if (remote) {
      add(
        'githubFile',
        'GitHub-Zugriffsdatei',
        () =>
            validGitHubTokenFile(File(token!).statSync()) &&
            _accessPath(token, 4),
        'The file is accessible. The content was not read.',
        'Check the configured GitHub file and read access. Use a regular file of 1 to 8192 bytes.',
      );
    }
    return {
      'schema': 'softwarefactory.setup.v1',
      'host': desktopMode ? 'windows' : 'server',
      'at': _reportTime(access.now()),
      'checks': list,
    };
  }
}
