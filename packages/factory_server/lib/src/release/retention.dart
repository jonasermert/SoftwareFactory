part of '../../factory_server.dart';

List<File> _backupFiles(Directory state) {
  final dir = Directory(p.join(state.path, 'backups'));
  _require(!FileSystemEntity.isLinkSync(dir.path));
  if (!dir.existsSync()) return [];
  return dir
      .listSync(followLinks: false)
      .whereType<File>()
      .where((f) => _backupName.hasMatch(p.basename(f.path)))
      .toList()
    ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
}

Future<bool> _verifiedDaily(File file) async {
  try {
    if (!_snapshotIsSealed(file)) return false;
    if (_sidecar(file) != (await sha256.bind(file.openRead()).first).toString())
      return false;
    final src = sql.sqlite3.open(file.path, mode: sql.OpenMode.readOnly);
    try {
      src.execute('PRAGMA trusted_schema=OFF');
      _check(src);
      if (src.userVersion != 1) return false;
      src.select('SELECT id FROM tasks LIMIT 1');
      src.select('SELECT id FROM task_events LIMIT 1');
    } finally {
      src.close();
    }
  } on Exception {
    return false;
  }
  return true;
}

Future<RowData> backupBudget(Directory state, int bytes) async {
  _require(bytes >= 0);
  var total = 0;
  String? keep;
  final eligible = <(String, int)>[];
  for (final file in _backupFiles(state)) {
    final name = p.basename(file.path);
    final manifest = File(p.setExtension(file.path, '.sha256'));
    final size =
        file.lengthSync() +
        (FileSystemEntity.typeSync(manifest.path, followLinks: false) ==
                FileSystemEntityType.file
            ? manifest.lengthSync()
            : 0);
    total += size;
    if (!name.startsWith('daily-')) continue;
    if (!await _verifiedDaily(file)) continue;
    if (keep == null) {
      keep = name;
    } else {
      eligible.add((name, size));
    }
  }
  var remaining = total;
  final candidates = <String>[];
  for (final (name, size) in eligible.reversed) {
    if (remaining <= bytes) break;
    candidates.add(name);
    remaining -= size;
  }
  return {
    'totalBytes': total,
    'keep': keep,
    'candidates': candidates,
    'projectedBytes': remaining,
    'shortfall': max(0, remaining - bytes),
  };
}

extension DailyBackup on Dashboard {
  // The byte plan checks SQLite and the manifest. Only the restore trial
  // checks that this dashboard can actually import the surviving rows.
  Future<bool> _canRestoreDaily(File file) async {
    try {
      final digest = _sidecar(file);
      if (digest == null) return false;
      await _verified(file, digest: digest, actor: null);
      return _snapshotIsSealed(file) &&
          _sidecar(file) == digest &&
          (await sha256.bind(file.openRead()).first).toString() == digest;
    } catch (_) {
      // Malformed legacy rows can also fail type checks during import.
      // No trial failure should prevent opening the live desktop.
      return false;
    }
  }

  Future<void> daily({String? budget}) async {
    if (!desktopMode) return;
    final today = DateTime.now()
        .toIso8601String()
        .substring(0, 10)
        .replaceAll('-', '');
    if (_backupDay == today) return;
    final state = db.file.parent;
    try {
      if (!_backupFiles(state)
          .any((f) => p.basename(f.path).startsWith('daily-$today-')))
        await snapshot(db.file, 'daily');
      final files = _backupFiles(state)
          .where((f) => p.basename(f.path).startsWith('daily-'));
      final limit =
          budget ?? Platform.environment['FACTORY_DAILY_BUDGET_BYTES'];
      Iterable<File> remove;
      var shortfall = 0;
      if (limit == null) {
        remove = files.skip(7);
        // Modification time alone cannot establish that a recent copy is
        // readable. Leave the old set intact and retry after repair.
        if (remove.isNotEmpty) {
          var recoverable = false;
          for (final file in files.take(7)) {
            if (await _canRestoreDaily(file)) {
              recoverable = true;
              break;
            }
          }
          if (!recoverable) {
            backupWarning = true;
            return;
          }
        }
      } else {
        final plan = await backupBudget(state, int.parse(limit, radix: 10));
        _require(plan['keep'] != null);
        remove = files.where(
          (f) => plan['candidates'].contains(p.basename(f.path)),
        );
        shortfall = plan['shortfall'];
        if (remove.isNotEmpty &&
            !await _canRestoreDaily(_backupPath(state, plan['keep']))) {
          backupWarning = true;
          return;
        }
      }
      for (final file in remove) {
        final sidecar = File(p.setExtension(file.path, '.sha256'));
        final hasManifest = _hasManifest(sidecar);
        _require(
          !FileSystemEntity.isLinkSync(file.path) && _snapshotIsSealed(file),
        );
        await file.delete();
        if (hasManifest) await sidecar.delete();
      }
      _backupDay = today;
      backupWarning = shortfall > 0;
    } on Exception {
      backupWarning = true;
    }
  }
}
