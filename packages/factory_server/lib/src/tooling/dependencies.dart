part of '../../factory_server.dart';

const _syncLock = [
  'pub',
  'get',
  '--offline',
  '--enforce-lockfile',
  '--no-example',
];
List<String> _upgrade(String name, bool offline) {
  _ensure(_pubName.hasMatch(name));
  return ['pub', 'upgrade', '--no-example', if (offline) '--offline', name];
}

Map<String, String> _versions(Directory dir) {
  final packages = _pubFile(dir, 'pubspec.lock')['packages'];
  _ensure(packages is RowData, 'manifest');
  return {
    for (final e in (packages as RowData).entries)
      if (_pubName.hasMatch(e.key) &&
          e.value is RowData &&
          e.value['version'] is String)
        e.key: e.value['version'],
  };
}

Future<List<int>> _editable(File file) async {
  _ensure(
    file.existsSync() &&
        !FileSystemEntity.isLinkSync(file.path) &&
        p.equals(file.resolveSymbolicLinksSync(), file.absolute.path) &&
        file.lengthSync() <= 262144 &&
        await singleLink(file.path),
    'unsupported',
  );
  final raw = file.readAsBytesSync();
  _ensure(
    raw.length <= 262144 &&
        !raw.contains(0) &&
        const LineSplitter().convert(utf8.decode(raw)).length <= 4000,
    'unsupported',
  );
  return raw;
}

Future<void> _replaceChecked(
  File file,
  List<int> before,
  List<int> after,
  Future<void> Function() authorize,
) async {
  final temp = File('${file.path}.${_identifier()}')
    ..createSync(exclusive: true);
  try {
    _protect(temp.path, 0x180);
    temp.writeAsBytesSync(after, flush: true);
    _protect(temp.path, file.statSync().mode & 0x1ff);
    _ensure(
      const ListEquality().equals(await _editable(file), before),
      'changed',
    );
    await authorize();
    _ensure(
      p.equals(file.resolveSymbolicLinksSync(), file.absolute.path) &&
          const ListEquality().equals(file.readAsBytesSync(), before),
      'changed',
    );
    temp.renameSync(file.path);
  } finally {
    if (temp.existsSync()) temp.deleteSync();
  }
}

Future<void> _stagePackage(
  Directory folder,
  Directory dest,
  Cancellation stop,
) async {
  final names = await _inspectGit(folder, ['ls-files', '-z', '--', '.']);
  var remaining = 512 * 1024 * 1024;
  for (final name in names.split('\x00').where((v) => v.isNotEmpty)) {
    _ensure(!stop.cancelled, 'cancelled');
    _ensure(
      !p.isAbsolute(name) && !name.split('/').contains('..'),
      'unsupported',
    );
    final src = File(p.join(folder.path, name));
    _ensure(
      src.existsSync() &&
          p.isWithin(folder.path, src.path) &&
          p.equals(src.resolveSymbolicLinksSync(), src.path),
      'unsupported',
    );
    remaining -= src.lengthSync();
    _ensure(remaining >= 0, 'size');
    final target = File(p.join(dest.path, name));
    _ensure(p.isWithin(dest.path, target.path), 'unsupported');
    target.parent.createSync(recursive: true);
    await src.copy(target.path);
  }
}

typedef _UpgradeCandidate = ({
  RowData row,
  List<int> before,
  List<int> after,
  Duration expiry,
});

class PackageManager {
  PackageManager(this.app, {FlutterExecutor? execute, SecurityCenter? security})
    : _execute = execute ?? _runFlutter,
      _security = security ?? app.security;
  final Dashboard app;
  final FlutterExecutor _execute;
  final SecurityCenter _security;
  final _watch = Stopwatch()..start();
  RowData job = {};
  Future<void>? running;
  Cancellation _stop = Cancellation();
  _UpgradeCandidate? _candidate;
  bool _guard = false, _locked = false, _closed = false;
  Object? _owner;
  bool get busy => _locked || running != null;
  Future<void> close() async {
    _closed = true;
    _stop.cancel();
    await running;
  }

  Future<RowData> catalog() async {
    final links = app.links();
    final latest = <String, RowData>{};
    for (final row in app.checks.summaries(links.keys.toSet())) {
      if (row['mode'] == 'outdated' && row['status'] == 'passed')
        latest.putIfAbsent(row['key'], () => row);
    }
    final projects = <RowData>[];
    for (final key in links.keys.sorted()) {
      if (!app.board.projects.containsKey(key)) continue;
      final packages = <RowData>[];
      final item = <String, dynamic>{
        'key': key,
        'repository': app.board.projects[key]!['repository'],
        'packages': packages,
      };
      projects.add(item);
      try {
        final dir = await _verifiedPackage(app, key, links[key]!);
        final current = File(p.join(dir.path, 'pubspec.lock')).existsSync()
            ? _versions(dir)
            : <String, String>{};
        final cached = latest[key];
        final updates = {
          for (final row in cached?['packages'] ?? []) row['name']: row,
        };
        item.addAll({'directory': dir.path, 'checked': cached?['started']});
        final deps = _directDependencies(dir);
        for (final name in deps.keys.sorted()) {
          final version = current[name], update = updates[name];
          packages.add({
            ...deps[name]!,
            'name': name,
            'current': version,
            for (final k in ['latest', 'resolvable'])
              k: update != null && version == update['current']
                  ? update[k]
                  : null,
          });
        }
      } catch (_) {
        item['error'] = 'manifest';
      }
    }
    return {'projects': projects, 'tools': app.checks.enabled};
  }

  Future<(RowData, List<int>)> _verified(
    String key,
    Object? directory,
    String name,
  ) async {
    final row = await app.inspectFlutter(key);
    _ensure(
      row['directory'] == directory &&
          row['changes'] == 0 &&
          row['commit'] != '(initial)',
      'changed',
    );
    final folder = Directory(row['directory']);
    _ensure(
      _directDependencies(folder).containsKey(name) &&
          FileSystemEntity.typeSync(
                p.join(folder.path, 'pubspec_overrides.yaml'),
                followLinks: false,
              ) ==
              FileSystemEntityType.notFound,
      'unsupported',
    );
    _ensure(_versions(folder).containsKey(name), 'manifest');
    return (row, await _editable(File(p.join(folder.path, 'pubspec.lock'))));
  }

  Future<RowData> handle(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final user = await identity(), sid = user['sid'];
    if (user['role'] != 'admin' || sid == null || _closed) throw const Denied();
    Future<void> authorize() async {
      final actor = await identity();
      if (_closed || actor['role'] != 'admin' || actor['sid'] != sid)
        throw const Denied();
    }

    final action = data['action'];
    if (action == 'packages') {
      final result = await catalog();
      await authorize();
      return result;
    }
    if (!app.checks.enabled) throw const Denied();
    _ensure(!_locked, 'busy');
    _locked = true;
    try {
      if (action == 'preparePackage') {
        final key = data['key'], name = data['package'];
        _ensure(key is String && name is String && _pubName.hasMatch(name));
        _ensure(
          !app.checks.busy && !app.releases.busy && running == null,
          'busy',
        );
        final (row, before) = await _verified(key, data['directory'], name);
        await authorize();
        final guard = data['security'] == true;
        if (guard) _security.freshIndex;
        _owner = sid;
        _guard = guard;
        job = {
          'id': _identifier(),
          'key': key,
          'package': name,
          'state': 'copy',
          'changes': [],
        };
        _candidate = null;
        _stop = Cancellation();
        running = _prepare(row, before, data['offline'] == true).whenComplete(
          () {
            running = null;
          },
        );
      } else {
        _ensure(job.isNotEmpty && sid == _owner && data['id'] == job['id']);
        if (action == 'cancelPackage') {
          _ensure(!['sync', 'applied', 'syncFailed'].contains(job['state']));
          _stop.cancel();
          _candidate = null;
          job['state'] = 'cancelled';
        } else if (action == 'applyPackage') {
          _ensure(
            !app.checks.busy && !app.releases.busy && running == null,
            'busy',
          );
          final candidate = _candidate;
          _ensure(candidate != null && job['state'] == 'ready');
          final name = job['package'];
          final (row, raw) = await _verified(
            job['key'],
            candidate!.row['directory'],
            name,
          );
          _ensure(
            const MapEquality().equals(row, candidate.row) &&
                const ListEquality().equals(raw, candidate.before) &&
                _watch.elapsed <= candidate.expiry,
            'changed',
          );
          final folder = Directory(row['directory']);
          await _replaceChecked(
            File(p.join(folder.path, 'pubspec.lock')),
            candidate.before,
            candidate.after,
            () async {
              await authorize();
              if (_guard)
                guardUpgrade(
                  candidate.before,
                  candidate.after,
                  name,
                  _security.freshIndex,
                );
            },
          );
          _candidate = null;
          job['state'] = 'sync';
          running = _sync(folder).whenComplete(() {
            running = null;
          });
        } else {
          _ensure(action == 'packageStatus');
        }
      }
      return {...job};
    } on CheckFailure {
      rethrow;
    } on Denied {
      rethrow;
    } catch (_) {
      throw const CheckFailure('unavailable');
    } finally {
      _locked = false;
    }
  }

  Future<bool> _run(Directory folder, List<String> args) async {
    _ensure(!_stop.cancelled, 'cancelled');
    final code = await _execute(
      folder,
      args,
      _stop,
      (_, {required isError}) {},
    );
    _ensure(!_stop.cancelled, 'cancelled');
    return code == 0;
  }

  Future<void> _sync(Directory folder) async {
    var status = 'syncFailed';
    try {
      if (await _run(folder, _syncLock)) status = 'applied';
    } catch (_) {
      // The confirmed lockfile has been written. Never claim a successful sync.
    } finally {
      job['state'] = status;
      if (_guard) _security.request(rescan: true);
    }
  }

  Future<void> _prepare(RowData row, List<int> before, bool offline) async {
    final name = job['package'] as String;
    try {
      final temp = await Directory.systemTemp.createTemp('factory-pub-');
      late List<int> after;
      try {
        final dest = Directory(temp.resolveSymbolicLinksSync());
        await _stagePackage(Directory(row['directory']), dest, _stop);
        final lock = File(p.join(dest.path, 'pubspec.lock'))
          ..writeAsBytesSync(before);
        final old = _versions(dest);
        for (final (mode, args) in [
          ('upgrade', _upgrade(name, offline)),
          ('analyze', _modes['analyze']!),
          ('test', _modes['test']!),
        ]) {
          _ensure(!_stop.cancelled, 'cancelled');
          job['state'] = mode;
          _ensure(await _run(dest, args), '${mode}Failed');
          if (mode == 'upgrade') {
            final next = _versions(dest);
            after = await _editable(lock);
            _ensure(next.containsKey(name));
            _ensure(pubNewer(next[name]!, old[name]!), 'unchanged');
            if (_guard) guardUpgrade(before, after, name, _security.freshIndex);
            job['changes'] = [
              for (final key in {...old.keys, ...next.keys}.sorted())
                if (old[key] != next[key])
                  {'name': key, 'before': old[key], 'after': next[key]},
            ];
          }
        }
        _ensure(
          const ListEquality().equals(await _editable(lock), after),
          'changed',
        );
      } finally {
        await temp.delete(recursive: true);
      }
      _ensure(!_stop.cancelled, 'cancelled');
      _candidate = (
        row: row,
        before: before,
        after: after,
        expiry: _watch.elapsed + const Duration(minutes: 15),
      );
      job['state'] = 'ready';
    } catch (e) {
      job['state'] = _stop.cancelled || e is Cancelled
          ? 'cancelled'
          : e is TimeoutException
          ? 'timeout'
          : e is CheckFailure
          ? e.code
          : 'unavailable';
    }
  }
}
