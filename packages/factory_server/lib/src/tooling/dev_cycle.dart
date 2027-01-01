part of '../../factory_server.dart';

const _cycleSkip = {'build', 'Pods', 'node_modules'};
const _cycleMetadata = {
  'pubspec.yaml',
  'pubspec.lock',
  'analysis_options.yaml',
};
final _cycleDirective = RegExp(
  r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

class DevSnapshot {
  DevSnapshot(
    this.branch,
    this.commit,
    this.files,
    this.packages,
    this.dependencies,
  );
  final String branch, commit;
  final Map<String, String> files, packages;
  final Map<String, Set<String>> dependencies;
  late final fingerprint = _digest(
    lab.canonicalEvidenceJson([branch, commit, files]),
  );

  String? _package(String path) {
    var parent = p.posix.dirname(path);
    while (true) {
      if (packages.containsKey(parent)) return parent;
      if (parent == '.') return null;
      parent = p.posix.dirname(parent);
    }
  }

  RowData changesFrom(DevSnapshot old) {
    final changed = {
      ...files.keys,
      ...old.files.keys,
    }.where((k) => files[k] != old.files[k]).sorted();
    final full =
        branch != old.branch ||
        commit != old.commit ||
        changed.any((name) => name.endsWith('.yaml') || name.endsWith('.lock'));
    final affected = (full ? files.keys : changed).toSet();
    final queue = affected.toList();
    while (queue.isNotEmpty) {
      final path = queue.removeLast();
      for (final state in [old, this]) {
        for (final name in state.dependencies[path] ?? const <String>{}) {
          if (affected.add(name)) queue.add(name);
        }
      }
    }
    final jobs = <String, List<String>>{};
    for (final path in affected.sorted()) {
      final package = _package(path);
      if (package == null) continue;
      final tests = jobs[package] ??= [];
      final rel = package == '.' ? path : path.substring(package.length + 1);
      if (files.containsKey(path) &&
          rel.startsWith('test/') &&
          rel.endsWith('_test.dart'))
        tests.add(rel);
    }
    return {
      'branch': branch,
      'commit': commit,
      'fingerprint': fingerprint,
      'changed': changed,
      'full': full,
      'packages': jobs,
    };
  }

  static Future<DevSnapshot> read(Directory root) async {
    final commit = await _inspectGit(root, ['rev-parse', '--verify', 'HEAD']);
    final branch = await _inspectGit(root, [
      'rev-parse',
      '--abbrev-ref',
      'HEAD',
    ]);
    final files = <String, String>{},
        packages = <String, String>{},
        sources = <String, String>{};
    Future<void> visit(Directory folder, String relative) async {
      await for (final entity in folder.list(followLinks: false)) {
        final name = p.basename(entity.path);
        final path = relative == '.' ? name : '$relative/$name';
        if (entity is Directory) {
          if (name.startsWith('.') ||
              _cycleSkip.contains(name) ||
              !_unlinked(entity) ||
              _featureType(p.join(entity.path, '.git')) !=
                  FileSystemEntityType.notFound)
            continue;
          await visit(entity, path);
          continue;
        }
        if (entity is! File || !_unlinked(entity)) continue;
        if (!_cycleMetadata.contains(name) &&
            (!name.endsWith('.dart') ||
                [
                  '.g.dart',
                  '.freezed.dart',
                  '.mocks.dart',
                  '.gr.dart',
                ].any(name.endsWith)))
          continue;
        final raw = await entity.readAsBytes();
        files[path] = _hashBytes(raw);
        if (name == 'pubspec.yaml') {
          final key = loadYaml(utf8.decode(raw))['name'];
          _allowed(
            key is String &&
                RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(key) &&
                !packages.containsValue(key),
          );
          packages[relative] = key;
        } else if (name.endsWith('.dart')) {
          sources[path] = utf8.decode(raw);
        }
      }
    }

    await visit(root, '.');
    final roots = {for (final e in packages.entries) e.value: e.key};
    final dependencies = <String, Set<String>>{};
    for (final e in sources.entries) {
      for (final match in _cycleDirective.allMatches(e.value)) {
        final uri = match[1]!;
        String target;
        if (uri.startsWith('package:')) {
          final parts = uri.substring(8).split('/');
          final owner = roots[parts.first];
          if (owner == null) continue;
          target = p.posix.join(owner, 'lib', parts.skip(1).join('/'));
        } else if (!uri.contains(':')) {
          target = p.posix.join(p.posix.dirname(e.key), uri);
        } else {
          continue;
        }
        (dependencies[p.posix.normalize(target)] ??= {}).add(e.key);
      }
    }
    return DevSnapshot(branch, commit, files, packages, dependencies);
  }
}

/// Track the start of a burst separately from the last edit so feedback
/// includes time spent coalescing rapid saves.
class DevChanges {
  DevChanges(this.previous, this.delay) : seen = previous;
  DevSnapshot previous, seen;
  final Duration delay;
  Duration? _start, _last;
  void retry(Duration tick) {
    _start = _last = tick;
  }

  RowData? observe(DevSnapshot current, Duration tick) {
    if (seen.fingerprint != current.fingerprint) {
      seen = current;
      _start ??= tick;
      _last = tick;
    }
    if (_start == null || tick - _last! < delay) return null;
    final batch = current.changesFrom(previous);
    batch['feedbackMs'] = ((tick - _start!).inMicroseconds / 1000).round();
    _start = null;
    return batch;
  }
}

typedef DevProcess = Future<int> Function(
  Directory,
  List<String>,
  Map<String, String>,
  Cancellation,
);
Future<int> _cycleProcess(
  Directory folder,
  List<String> args,
  Map<String, String> env,
  Cancellation stop,
) => LocalProcesses(
  (line, {required isError}) => (isError ? stderr : stdout).write(line),
  environment: env,
  inherit: false,
).run(Command('.', args), folder, const Duration(days: 1), stop);

Future<RowData> executeDevChanges(
  Directory root,
  Directory sdk,
  RowData batch,
  Future<String> Function() current, {
  DevProcess run = _cycleProcess,
  Cancellation? shutdown,
  Duration interval = const Duration(milliseconds: 250),
}) async {
  final cache = p.join(sdk.path, 'bin', 'cache');
  final dart = File(
        p.join(
          cache,
          'dart-sdk',
          'bin',
          Platform.isWindows ? 'dart.exe' : 'dart',
        ),
      ),
      snapshot = File(p.join(cache, 'flutter_tools.snapshot'));
  _allowed(
    !p.equals(root.path, sdk.path) &&
        !p.isWithin(root.path, sdk.path) &&
        [dart, snapshot].every(
          (f) =>
              f.existsSync() &&
              p.isWithin(sdk.path, f.resolveSymbolicLinksSync()),
        ),
  );
  final env = checkEnvironment(Platform.environment)
    ..addAll({
      'FLUTTER_ROOT': sdk.path,
      'CI': 'true',
      'FLUTTER_SUPPRESS_ANALYTICS': 'true',
    });
  const stale = {'state': 'stale', 'results': []};
  final results = <RowData>[];
  final RowData jobs = batch['packages'];
  Future<bool> changed() async =>
      shutdown?.cancelled == true || await current() != batch['fingerprint'];
  for (final e in jobs.entries) {
    final tests = (e.value as List).cast<String>();
    final path = p.normalize(p.joinAll([root.path, ...e.key.split('/')]));
    final folder = Directory(path);
    _allowed(
      (p.equals(root.path, path) || p.isWithin(root.path, path)) &&
          tests.every(
            (s) =>
                s.startsWith('test/') &&
                s.endsWith('_test.dart') &&
                !s.contains('\\') &&
                !s.split('/').contains('..'),
          ),
    );
    for (final command in [
      ['analyze', '--no-pub'],
      if (tests.isNotEmpty) ['test', '--no-pub', ...tests],
    ]) {
      if (!_unlinked(folder) || await changed()) return stale;
      final cancel = Cancellation();
      var ended = false;
      Future<void> monitor() async {
        while (!ended) {
          await Future<void>.delayed(interval);
          if (ended) break;
          try {
            if (!await changed()) continue;
          } catch (_) {
            // A new edit can temporarily leave a partial manifest.
          }
          cancel.cancel();
          return;
        }
      }

      final watcher = monitor();
      int code;
      try {
        code = await run(
          folder,
          [dart.path, snapshot.path, '--suppress-analytics', ...command],
          env,
          cancel,
        );
      } on Cancelled {
        return stale;
      } finally {
        ended = true;
        await watcher;
      }
      if (cancel.cancelled) return stale;
      results.add({'package': e.key, 'command': command.first, 'code': code});
    }
  }
  if (await changed()) return stale;
  return {
    'state': results.any((r) => r['code'] != 0) ? 'failed' : 'finished',
    'results': results,
  };
}

Future<void> watchDevelopment(
  Directory project, {
  Directory? sdk,
  int debounceMs = 400,
}) async {
  _allowed(debounceMs >= 50 && debounceMs <= 5000);
  final root = Directory(project.resolveSymbolicLinksSync());
  final top = await _inspectGit(root, ['rev-parse', '--show-toplevel']);
  _allowed(p.equals(root.path, Directory(top).resolveSymbolicLinksSync()));
  final tools = sdk == null ? null : Directory(sdk.resolveSymbolicLinksSync());
  final changes = DevChanges(
    await DevSnapshot.read(root),
    Duration(milliseconds: debounceMs),
  );
  final shutdown = Cancellation();
  final interrupt = ProcessSignal.sigint.watch().listen(
    (_) => shutdown.cancel(),
  );
  final clock = Stopwatch()..start();
  Future<void> emit(RowData data) async {
    stdout.writeln(jsonEncode(data));
    await stdout.flush();
  }

  try {
    await emit({
      'state': 'watching',
      'fingerprint': changes.previous.fingerprint,
    });
    while (!shutdown.cancelled) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (shutdown.cancelled) break;
      final current = await DevSnapshot.read(root);
      final batch = changes.observe(current, clock.elapsed);
      if (batch == null) continue;
      await emit(batch);
      if (tools != null) {
        final report = await executeDevChanges(
          root,
          tools,
          batch,
          () async => (await DevSnapshot.read(root)).fingerprint,
          shutdown: shutdown,
        );
        await emit(report);
        if (report['state'] == 'stale') {
          changes.retry(clock.elapsed);
          continue;
        }
      }
      changes.previous = current;
    }
  } finally {
    await interrupt.cancel();
  }
}
