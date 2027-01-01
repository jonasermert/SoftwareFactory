part of '../../factory_server.dart';

/// Host configuration only. No path or executable comes from a form.
class StarterHost {
  StarterHost({
    Map<String, String>? environment,
    this.executor,
    this.lifetime = const Duration(minutes: 30),
  }) : env = environment ?? Platform.environment;
  final Map<String, String> env;
  final Duration lifetime;
  final Future<String> Function(Command, Directory, Cancellation)? executor;
  (String, String) location() {
    final sdk = env['FACTORY_FLUTTER_SDK'] ?? '',
        target = env['FACTORY_STARTER_ROOT'] ?? '';
    _allowed(
      p.isAbsolute(sdk) &&
          p.isAbsolute(target) &&
          Directory(target).existsSync() &&
          _unlinked(Directory(target)),
      'FACTORY_FLUTTER_SDK and FACTORY_STARTER_ROOT Checking the host.',
    );
    final tool = File(
      p.join(sdk, 'bin', Platform.isWindows ? 'flutter.bat' : 'flutter'),
    );
    _allowed(
      tool.existsSync() &&
          !FileSystemEntity.isLinkSync(tool.path) &&
          (Platform.isWindows || (tool.statSync().mode & 0x49) != 0) &&
          File(p.join(sdk, 'packages', 'flutter', 'pubspec.yaml')).existsSync(),
      'Flutter SDK incomplete.',
    );
    return (tool.resolveSymbolicLinksSync(), target);
  }

  Future<String> run(Command command, Directory cwd, Cancellation stop) async {
    if (executor != null) return executor!(command, cwd, stop);
    final output = StringBuffer();
    final runner = LocalProcesses(
      (text, {required isError}) {
        if (!isError && output.length < 65536)
          output.write(
            text.substring(0, min(65536 - output.length, text.length)),
          );
      },
      environment: {
        ..._toolEnvironment(env),
        'FLUTTER_ROOT': p.dirname(p.dirname(command.argv.first)),
        'FLUTTER_SUPPRESS_ANALYTICS': 'true',
      },
      inherit: false,
    );
    final code = await runner.run(
      command,
      cwd,
      const Duration(seconds: 180),
      stop,
    );
    _allowed(
      !stop.cancelled && code == 0,
      'Flutter call failed · ${command.argv[1]}',
    );
    return output.toString();
  }
}

Future<Map<String, String>> _starterInventory(Directory root) async {
  _allowed(root.existsSync() && _unlinked(root));
  final files = <String, String>{};
  final entries = await root.list(recursive: true, followLinks: false).toList();
  for (final entry in entries.sortedBy((e) => e.path)) {
    _allowed(_unlinked(entry), 'Linked output.');
    if (entry is Directory) continue;
    _allowed(entry is File);
    final file = entry as File;
    final identity = await _storageIdentity(file);
    _allowed(identity != null, 'Invalid output file.');
    final hash = await sha256.bind(file.openRead()).first;
    _allowed(_unlinked(file) && await _storageIdentity(file) == identity);
    files[p.split(p.relative(file.path, from: root.path)).join('/')] = hash
        .toString();
  }
  return files;
}

void _starterWrite(
  Directory root,
  String name,
  List<int> bytes, {
  bool append = false,
}) {
  final file = File(p.joinAll([root.path, ...name.split('/')]));
  _allowed(p.isWithin(root.path, file.path));
  file.parent.createSync(recursive: true);
  _allowed(_unlinked(file.parent) && !FileSystemEntity.isLinkSync(file.path));
  file.writeAsBytesSync(bytes, mode: append ? FileMode.append : FileMode.write);
}

void _installNotes(Directory root, RowData plan) {
  final features = plan['features'] as List;
  final offline = features.contains('offline'),
      tests = features.contains('tests'),
      routing = offline || features.contains('routing');
  _allowed(
    !tests || routing,
    'For the Notes tests, select routing or offline.',
  );
  if (!routing) return;
  final spec = File(p.join(root.path, 'pubspec.yaml'));
  final data =
      jsonDecode(jsonEncode(loadYaml(spec.readAsStringSync()))) as RowData;
  void add(String section, RowData requested) {
    final deps = data[section] ??= <String, dynamic>{};
    for (final e in requested.entries) {
      _allowed(
        !deps.containsKey(e.key) ||
            const DeepCollectionEquality().equals(deps[e.key], e.value),
        'Divergent dependency · ${e.key}',
      );
      deps[e.key] = e.value;
    }
  }

  add('dependencies', {
    if (data['dependencies']?['material_ui'] == null) 'material_ui': '^1.1.0',
    'flutter_riverpod': '^3.0.0',
    'go_router': '^16.0.0',
    if (offline) 'shared_preferences': '^2.5.0',
  });
  add('dev_dependencies', {
    'flutter_test': {'sdk': 'flutter'},
    if (tests) 'integration_test': {'sdk': 'flutter'},
  });
  _starterWrite(
    root,
    'pubspec.yaml',
    utf8.encode('${_prettyJSON.convert(data)}\n'),
  );
  for (final group in ['routing', if (offline) 'offline', if (tests) 'tests']) {
    for (final e in _notesSources[group]!.entries) {
      _starterWrite(
        root,
        e.key,
        utf8.encode(e.value.replaceAll('APP_PACKAGE', plan['package'])),
        append: e.key == 'README.md' && group != 'routing',
      );
    }
  }
}

void _moveNew(FileSystemEntity source, FileSystemEntity target) {
  _allowed(
    FileSystemEntity.typeSync(target.path, followLinks: false) ==
        FileSystemEntityType.notFound,
    'Target already identified.',
  );
  final moved = using((arena) {
    if (Platform.isWindows) {
      return win.MoveFile(
        win.PCWSTR(source.path.toNativeUtf16(allocator: arena)),
        win.PCWSTR(target.path.toNativeUtf16(allocator: arena)),
      ).value;
    }
    final libc = ffi.DynamicLibrary.process();
    final src = source.path.toNativeUtf8(allocator: arena),
        dest = target.path.toNativeUtf8(allocator: arena);
    if (Platform.isLinux && libc.providesSymbol('renameat2')) {
      final rename = libc
          .lookupFunction<
            ffi.Int32 Function(
              ffi.Int32,
              ffi.Pointer<Utf8>,
              ffi.Int32,
              ffi.Pointer<Utf8>,
              ffi.Uint32,
            ),
            int Function(int, ffi.Pointer<Utf8>, int, ffi.Pointer<Utf8>, int)
          >('renameat2');
      return rename(-100, src, -100, dest, 1) == 0;
    }
    if (Platform.isMacOS && libc.providesSymbol('renamex_np')) {
      final rename = libc
          .lookupFunction<
            ffi.Int32 Function(
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Uint32,
            ),
            int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int)
          >('renamex_np');
      return rename(src, dest, 4) == 0;
    }
    return false;
  });
  _allowed(
    moved,
    'Takeover not possible. Checking the goal, rights and file system.',
  );
}

class _StarterBuild {
  _StarterBuild(this.host, this.item, this.plan) : location = host.location();
  final StarterHost host;
  final RowData item, plan;
  final (String, String) location;
  final stop = Cancellation();
  final id = _random(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  String state = 'running', error = '';
  Map<String, String> files = {};
  RowData sdk = {};
  Directory? stage;
  late Directory root;
  Timer? timer;
  Future<void>? run;
  int deadline = 0;
  bool get busy => ['running', 'ready'].contains(state);
  String get binding => _orderHash([id, item, plan, sdk, files, location.$2]);
  void cleanup() {
    timer?.cancel();
    final folder = stage;
    if (folder != null) {
      try {
        if (folder.existsSync() && _unlinked(folder))
          folder.deleteSync(recursive: true);
      } on FileSystemException {
        error = 'Check empty temporary folders on the host.';
      }
      stage = null;
    }
  }

  void discard([String reason = 'verworfen']) {
    stop.cancel();
    if (state == 'ready') {
      state = reason;
      cleanup();
    }
  }

  Future<void> start() async {
    try {
      _allowed(host.location() == location);
      final name = plan['package'] as String;
      _allowed(
        _templateComponent(name),
        'Package name not allowed for this host.',
      );
      final temp = stage = Directory(location.$2).createTempSync('.factory-');
      root = Directory(p.join(temp.path, name));
      Future<String> execute(List<String> args) =>
          host.run(Command('.', [location.$1, ...args]), temp, stop);
      final version = decodeUniqueJson(
        await execute(['--version', '--machine']),
      );
      final revision = version['frameworkRevision'];
      _allowed(
        !stop.cancelled &&
            revision is String &&
            RegExp(r'^[a-f0-9]{40}$').hasMatch(revision) &&
            _filled(version['frameworkVersion']) &&
            revision == (host.env['FACTORY_FLUTTER_REVISION'] ?? revision),
        'Testing the SDK audit.',
      );
      sdk = {'version': version['frameworkVersion'], 'revision': revision};
      await execute([
        'create',
        '--no-pub',
        '--empty',
        '--org',
        plan['organization'],
        '--project-name',
        name,
        '--platforms',
        plan['platforms'].join(','),
        name,
      ]);
      _allowed(!stop.cancelled);
      await _starterInventory(root);
      for (final entry in (item['files'] as RowData).entries) {
        _starterWrite(root, entry.key, _renderTemplate(entry.value, plan));
      }
      _installNotes(root, plan);
      final spec = loadYaml(
        File(p.join(root.path, 'pubspec.yaml')).readAsStringSync(),
      );
      _allowed(
        spec['name'] == name &&
            spec['dependencies']['flutter']['sdk'] == 'flutter' &&
            File(p.join(root.path, 'lib', 'main.dart')).existsSync(),
      );
      files = await _starterInventory(root);
      _allowed(!stop.cancelled);
      state = 'ready';
      deadline = DateTime.now().add(host.lifetime).millisecondsSinceEpoch;
      timer = Timer(host.lifetime, () => discard('expired'));
    } catch (e) {
      state = stop.cancelled ? 'cancelled' : 'failed';
      error = e is Denied ? e.reason : 'Check SDK, template files and rights.';
      cleanup();
    }
  }

  Future<void> verify() async {
    _allowed(
      host.location() == location && ['ready', 'Acquisition'].contains(state),
    );
    final latest = await _starterInventory(root);
    _allowed(
      ['ready', 'Acquisition'].contains(state) &&
          const MapEquality().equals(latest, files),
      'Changed inventory since generation.',
    );
    if (state == 'ready')
      _allowed(
        !stop.cancelled &&
            DateTime.now().millisecondsSinceEpoch < deadline &&
            p.equals(root.parent.parent.path, location.$2) &&
            _unlinked(root.parent),
      );
  }

  void install(String token) {
    _allowed(
      state == 'ready' &&
          token == binding &&
          host.location() == location &&
          _unlinked(root) &&
          DateTime.now().millisecondsSinceEpoch < deadline,
      'Preview no longer current.',
    );
    final target = Directory(p.join(location.$2, plan['package']));
    _moveNew(root, target);
    state = 'Acquisition';
    root = target;
    cleanup();
  }
}
