part of '../../factory_server.dart';

void _check(sql.Database db) {
  if (db.select('PRAGMA quick_check').single.values.single != 'ok' ||
      db.select('PRAGMA foreign_key_check').isNotEmpty) {
    throw const FormatException('Invalid board or references');
  }
}

Uint8List _random(int count) {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(count, (_) => random.nextInt(256)));
}

// POSIX mode_t is 16 bits on Darwin and 32 bits on Linux. Avoid spawning a
// shell utility when provisioning a new profile in a restricted container.
void _protect(String path, int mode) {
  if (Platform.isWindows) return;
  final libc = ffi.DynamicLibrary.process();
  final chmod = Platform.isMacOS
      ? libc.lookupFunction<
          ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Uint16),
          int Function(ffi.Pointer<Utf8>, int)
        >('chmod')
      : libc.lookupFunction<
          ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Uint32),
          int Function(ffi.Pointer<Utf8>, int)
        >('chmod');
  using((arena) {
    if (chmod(path.toNativeUtf8(allocator: arena), mode) != 0) {
      throw FileSystemException('Cannot protect profile data', path);
    }
  });
}

Future<void> _privateDirectory(Directory folder) async {
  if (FileSystemEntity.isLinkSync(folder.path))
    throw const FormatException('Linked directory');
  if (!folder.existsSync()) {
    await folder.create(recursive: true);
    _protect(folder.absolute.path, 0x1c0); // 0700
  }
}

Future<String> snapshot(File source, String kind) async {
  if (!['daily', 'manual', 'before-restore', 'migration'].contains(kind) ||
      FileSystemEntity.isLinkSync(source.path)) {
    throw const FormatException('Invalid backup source or kind');
  }
  final folder = Directory(p.join(source.parent.path, 'backups'));
  await _privateDirectory(folder);
  final time = DateTime.now()
      .toIso8601String()
      .substring(0, 19)
      .replaceAll(RegExp('[:-]'), '')
      .replaceFirst('T', '-');
  final nonce = _random(4)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  final name = '$kind-$time-$nonce.sqlite3';
  final tmp = await folder.createTemp('.snapshot-');
  try {
    final stage = File(p.join(tmp.path, name));
    final src = sql.sqlite3.open(source.path, mode: sql.OpenMode.readOnly);
    try {
      src.execute('PRAGMA trusted_schema=OFF');
      final dest = sql.sqlite3.open(stage.path);
      try {
        await src.backup(dest).drain<void>();
        dest.execute('PRAGMA trusted_schema=OFF');
        dest.execute('PRAGMA journal_mode=DELETE');
        dest.execute('PRAGMA secure_delete=ON');
        final tables = dest
            .select("SELECT name FROM sqlite_master WHERE type='table'")
            .map((row) => row['name'])
            .toSet();
        if (tables.contains('sessions')) dest.execute('DELETE FROM sessions');
        if (tables.contains('operations'))
          dest.execute("DELETE FROM operations WHERE kind='pair'");
        _check(dest);
      } finally {
        dest.close();
      }
    } finally {
      src.close();
    }
    _protect(stage.path, 0x180);
    final target = p.join(folder.path, name);
    final manifest = File(p.setExtension(target, '.sha256'));
    if (FileSystemEntity.typeSync(target, followLinks: false) !=
            FileSystemEntityType.notFound ||
        FileSystemEntity.typeSync(manifest.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
      throw const FileSystemException('Backup collision');
    }
    if (kind != 'migration') {
      final digest = await sha256.bind(stage.openRead()).first;
      final sidecar = File(p.setExtension(stage.path, '.sha256'));
      await sidecar.writeAsString(digest.toString(), flush: true);
      await sidecar.rename(manifest.path);
    }
    try {
      await stage.rename(target);
    } catch (_) {
      if (kind != 'migration') await manifest.delete();
      rethrow;
    }
    return name;
  } finally {
    await tmp.delete(recursive: true);
  }
}

/// Drift custom SQL keeps legacy column order, indexes and SQLite user_version.
final class BoardStore extends GeneratedDatabase {
  BoardStore._(this.file, sql.Database database)
    : super(NativeDatabase.opened(database, enableMigrations: false));
  final File file;
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo> get allTables => const [];

  static Future<BoardStore> open(Directory state) => _open(state, false);

  static Future<BoardStore> _open(Directory state, bool trial) async {
    await _privateDirectory(state);
    final file = File(p.join(state.path, 'board.sqlite3'));
    if (FileSystemEntity.isLinkSync(file.path))
      throw const FormatException('Linked database');
    final existing = file.existsSync() && file.lengthSync() > 0;
    final db = sql.sqlite3.open(file.path);
    try {
      if (!existing) _protect(file.absolute.path, 0x180); // 0600
      db.execute('PRAGMA busy_timeout=10000');
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('BEGIN IMMEDIATE');
      final version = db.userVersion;
      if (version != 0 && version != 1)
        throw const FormatException('Unknown board version');
      final names = db
          .select("SELECT name FROM sqlite_master WHERE type='table'")
          .map((r) => r['name'])
          .toSet();
      if (names.isNotEmpty &&
          !names.any({'tasks', 'accounts', 'pilot_state'}.contains))
        throw const FormatException('Foreign database in profile');
      if (version == 1 && !names.containsAll(['tasks', 'task_events']))
        throw const FormatException('Incomplete Board Database');
      if (existing) {
        _check(db);
        if (version == 0) await snapshot(file, 'migration');
      }
      if (version == 0 && names.contains('tasks')) {
        db.execute(
          'ALTER TABLE tasks ADD COLUMN revision INTEGER NOT NULL DEFAULT 1',
        );
        db.execute(
          "ALTER TABLE tasks ADD COLUMN details TEXT NOT NULL DEFAULT '{}'",
        );
      }
      for (final ddl in _schema) {
        db.execute(ddl);
      }
      if (version == 0) {
        db.execute(
          "INSERT INTO task_events(task,kind,message) SELECT id,'migrated','Card imported' FROM tasks",
        );
        db.userVersion = 1;
      }
      db.select(
        'SELECT id,project,title,state,revision,details FROM tasks LIMIT 0',
      );
      db.select(
        'SELECT name,display,role,projects,enabled,salt,verifier FROM accounts LIMIT 0',
      );
      _check(db);
      db.execute('COMMIT');
      final store = trial ? _Rehearsal(file, db) : BoardStore._(file, db);
      // Drift only closes a delegate after ensureOpen. Acquire it even if the
      // process serves only static files before shutting down.
      await store.customSelect('SELECT 1').getSingle();
      return store;
    } catch (_) {
      if (!db.autocommit) db.execute('ROLLBACK');
      db.close();
      rethrow;
    }
  }

  Future<T> write<T>(Future<T> Function() body) => transaction(() async {
    // Acquire the reserved lock before reading credentials or revision numbers.
    await customStatement('UPDATE accounts SET enabled=enabled WHERE 0');
    return body();
  });

  Future<List<RowData>> rows(
    String query, [
    List<Object> args = const [],
  ]) async {
    final result = await customSelect(
      query,
      variables: [
        for (final value in args)
          switch (value) {
            int n => Variable.withInt(n),
            String s => Variable.withString(s),
            _ => throw ArgumentError('Invalid SQL parameter'),
          },
      ],
    ).get();
    return result.map((r) => r.data).toList();
  }

  Future<void> audit(String actor, String action, [String target = '']) =>
      customStatement('INSERT INTO audit(actor,action,target) VALUES (?,?,?)', [
        actor,
        action,
        target,
      ]);
}

// A named backup must stand on its own. SQLite may open a snapshot with
// a journal successfully even though restoring the main file would lose data.
bool _snapshotIsSealed(File file) {
  for (final suffix in ['-wal', '-journal', '-shm']) {
    final path = '${file.path}$suffix';
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) continue;
    if (type != FileSystemEntityType.file ||
        (suffix != '-shm' && File(path).lengthSync() != 0))
      return false;
  }
  return true;
}

Future<List<RowData>> listBackups(Directory state) async {
  final files = _backupFiles(state);
  final entries = <RowData>[];
  for (final file in files) {
    final name = p.basename(file.path);
    try {
      final header = await file
          .openRead(0, 100)
          .fold<List<int>>([], (bytes, chunk) => bytes..addAll(chunk));
      final version =
          header.length == 100 &&
              latin1.decode(header.take(16).toList()) == 'SQLite format 3\x00'
          ? ByteData.sublistView(Uint8List.fromList(header)).getUint32(60)
          : null;
      final sidecar = File(p.setExtension(file.path, '.sha256'));
      final legacy = !_hasManifest(sidecar);
      if (!legacy && sidecar.lengthSync() > 64) throw const FormatException();
      final digest = (await sha256.bind(file.openRead()).first).toString();
      entries.add({
        'file': name,
        'at': file.lastModifiedSync().toUtc().toIso8601String(),
        'size': file.lengthSync(),
        'schema': version,
        'sha256': digest,
        'legacy': legacy,
        'eligible':
            version == 1 &&
            _snapshotIsSealed(file) &&
            (legacy || sidecar.readAsStringSync() == digest),
      });
    } on Exception {
      entries.add({'file': name, 'eligible': false});
    }
  }
  return entries;
}
