part of '../../factory_server.dart';

/// Rehearsal of a complete local profile, including private records. Keep
/// separate from the filtered transfer and migration backup operations.
Future<RowData> restoreProfileCopy(File file, Directory destination) async {
  _allowed(
    file.existsSync() &&
        !FileSystemEntity.isLinkSync(file.path) &&
        file.lengthSync() >= 16,
  );
  final handle = file.openSync();
  try {
    _allowed(
      const ListEquality<int>().equals(
        handle.readSync(16),
        ascii.encode('SQLite format 3\x00'),
      ),
    );
  } finally {
    handle.closeSync();
  }
  final parent = _platformRoot(destination.absolute.parent.path);
  final target = Directory(p.join(parent.path, p.basename(destination.path)));
  _allowed(
    FileSystemEntity.typeSync(target.path, followLinks: false) ==
        FileSystemEntityType.notFound,
  );
  final stage = parent.createTempSync('.restore-');
  try {
    _protect(stage.path, 0x1c0);
    final copy = File(p.join(stage.path, 'profile.sqlite'));
    final source = sql.sqlite3.open(file.path, mode: sql.OpenMode.readOnly);
    final tables = <String>[];
    try {
      source.execute(
        'PRAGMA trusted_schema=OFF; PRAGMA query_only=ON; PRAGMA busy_timeout=5000',
      );
      final db = sql.sqlite3.open(copy.path);
      try {
        db.execute('PRAGMA trusted_schema=OFF');
        await source.backup(db).drain<void>();
        db.execute('PRAGMA journal_mode=DELETE');
        _allowed(
          db.select('PRAGMA integrity_check').single.values.single == 'ok',
        );
        for (final row in db.select(
          "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name",
        ))
          tables.add(row['name']);
      } finally {
        db.close();
      }
    } finally {
      source.close();
    }
    _protect(copy.path, 0x180);
    _moveNew(stage, target);
    return {'integrity': 'ok', 'tables': tables};
  } finally {
    if (stage.existsSync()) stage.deleteSync(recursive: true);
  }
}

Future<bool> interruptedWriterDrill() async {
  final dir = Directory.systemTemp.createTempSync('factory-drill-');
  try {
    Future<int> worker(String mode) => _trialExec(
      Platform.resolvedExecutable,
      [
        if (Platform.script.path.endsWith('.dart'))
          Platform.script
              .resolve('../lib/src/flutter/profile_worker.dart')
              .toFilePath(),
        '--profile-drill-worker',
        mode,
      ],
      dir,
      10,
    );
    return await worker('write') == 2 && await worker('inspect') == 0;
  } finally {
    await dir.delete(recursive: true);
  }
}
