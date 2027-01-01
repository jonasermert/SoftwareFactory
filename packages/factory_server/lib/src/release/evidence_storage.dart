part of '../../factory_server.dart';

Future<int> _diskFree(Directory directory) async {
  if (Platform.isWindows) {
    return using((arena) {
      final value = arena<ffi.Uint64>();
      final path = win.PCWSTR(
        directory.absolute.path.toNativeUtf16(allocator: arena),
      );
      _allowed(
        win.GetDiskFreeSpaceEx(path, value, ffi.nullptr, ffi.nullptr).value,
      );
      return value.value;
    });
  }
  final result = await Process.run(
    '/bin/df',
    ['-kP', directory.absolute.path],
    environment: {'LC_ALL': 'C'},
  );
  _allowed(result.exitCode == 0);
  final line = const LineSplitter().convert(result.stdout).last;
  return int.parse(RegExp(r'\s(\d+)\s+\d+%\s+').firstMatch(line)![1]!) * 1024;
}

Future<(int, int)?> _storageIdentity(File file) async {
  if (Platform.isWindows) {
    return using((arena) {
      final path = win.PCWSTR(file.path.toNativeUtf16(allocator: arena));
      final handle = win.CreateFile(
        path,
        0,
        win.FILE_SHARE_READ,
        ffi.nullptr,
        win.OPEN_EXISTING,
        win.FILE_FLAG_OPEN_REPARSE_POINT,
        null,
      ).value;
      if (handle == win.INVALID_HANDLE_VALUE) throw const FileSystemException();
      try {
        final ptr = arena<win.BY_HANDLE_FILE_INFORMATION>();
        if (!win.GetFileInformationByHandle(handle, ptr).value)
          throw const FileSystemException();
        final info = ptr.ref;
        if (info.nNumberOfLinks != 1 || info.dwFileAttributes & 0x400 != 0)
          return null;
        final modified =
            (info.ftLastWriteTime.dwHighDateTime << 32) |
            info.ftLastWriteTime.dwLowDateTime;
        return (
          (info.nFileIndexHigh << 32) | info.nFileIndexLow,
          (modified - 116444736000000000) * 100,
        );
      } finally {
        win.CloseHandle(handle);
      }
    });
  }
  final result = await Process.run(
    '/usr/bin/stat',
    [
      if (Platform.isMacOS) ...[
        '-f',
        '%l %i %.9Fm',
      ] else ...[
        '-c',
        '%h %i %Y %y',
        '--',
      ],
      file.absolute.path,
    ],
    environment: {'LC_ALL': 'C', 'TZ': 'UTC'},
  );
  if (result.exitCode != 0) throw const FileSystemException();
  final parts = (result.stdout as String).trim().split(' ');
  if (parts[0] != '1') return null;
  final secs = int.parse(parts[2].split('.').first);
  final fraction = RegExp(r'\.([0-9]+)').firstMatch(result.stdout)?[1] ?? '0';
  return (
    int.parse(parts[1]),
    secs * 1000000000 + int.parse(fraction.padRight(9, '0').substring(0, 9)),
  );
}

bool _evidenceRoot(Directory root) =>
    root.existsSync() &&
    !FileSystemEntity.isLinkSync(root.path) &&
    !FileSystemEntity.isLinkSync(root.parent.path);

Future<RowData> _storageEntry(
  File entry,
  String protected,
  bool active,
  int stamp,
) async {
  final name = p.basename(entry.path);
  try {
    final type = FileSystemEntity.typeSync(entry.path, followLinks: false);
    final identity = type == FileSystemEntityType.file
        ? await _storageIdentity(entry)
        : null;
    if (identity == null ||
        !_evidenceRoot(entry.parent) ||
        FileSystemEntity.isLinkSync(entry.path)) {
      return {'name': name, 'reason': 'Link or special file'};
    }
    final age = ((stamp - identity.$2 ~/ 1000000000) / 86400).floor();
    final ext = p.extension(name);
    var reason = active
        ? 'Active'
        : !['.tmp', '.log'].contains(ext)
        ? 'Reserved'
        : age < 30
        ? 'Younger than 30 Days'
        : '';
    String? sha;
    final size = entry.lengthSync();
    if (reason.isEmpty) {
      sha = (await sha256.bind(entry.openRead()).first).toString();
      if (await _storageIdentity(entry) != identity ||
          FileSystemEntity.isLinkSync(entry.path))
        throw const FileSystemException();
      if (protected.contains(sha) || protected.contains(name))
        reason = 'Referenced';
    }
    return {
      'name': name,
      'size': size,
      'type': ext,
      'days': age,
      'reason': reason,
      'sha': sha,
      'mtime': identity.$2,
      'inode': identity.$1,
    };
  } on FileSystemException {
    return {'name': name, 'reason': 'Not legible'};
  } on ProcessException {
    return {'name': name, 'reason': 'Not legible'};
  }
}

Future<List<RowData>> _storageInventory(
  Directory root,
  String refs,
  bool active,
  int stamp,
) async {
  if (!_evidenceRoot(root)) return [];
  final files = root.listSync(followLinks: false).map((e) => e.path).sorted();
  return [
    for (final path in files)
      await _storageEntry(File(path), refs, active, stamp),
  ];
}

List<RowData> storageGroups(List<RowData> rows) {
  final groups = <(String, String), RowData>{};
  for (final row in rows) {
    final String type = row['type'] ?? 'unknown';
    final purpose =
        const {
          '.log': 'Protocol',
          '.tmp': 'Temporary',
          '.zip': 'Archive',
          '.sqlite3': 'Backup',
        }[type] ??
        'Evidence';
    final age = row['days'] == null
        ? 'unknown'
        : row['days'] >= 30
        ? 'from 30 Days'
        : 'Under30 Days';
    final group = groups.putIfAbsent(
      (type, age),
      () => {
        'type': type,
        'age': age,
        'purpose': purpose,
        'count': 0,
        'bytes': 0,
      },
    );
    group['count']++;
    group['bytes'] += row['size'] ?? 0;
  }
  return groups.values.toList();
}

Future<RowData> _cleanStorage(
  Directory root,
  List snapshot,
  List<RowData> current,
  String refs,
  bool active,
  int stamp,
) async {
  final files = {for (final row in current) row['name']: row};
  final removed = <String>[], skipped = <String>[];
  const equality = DeepCollectionEquality();
  for (final row in snapshot) {
    final String name = row['name'];
    if (active ||
        row['reason'] != '' ||
        !equality.equals(files[name], row) ||
        !_evidenceRoot(root) ||
        p.basename(name) != name ||
        !['.log', '.tmp'].contains(p.extension(name))) {
      skipped.add(name);
      continue;
    }
    final file = File(p.join(root.path, name));
    try {
      final fresh = await _storageEntry(file, refs, active, stamp);
      if (!equality.equals(row, fresh) ||
          !_evidenceRoot(root) ||
          FileSystemEntity.isLinkSync(file.path)) {
        skipped.add(name);
        continue;
      }
      file.deleteSync();
      removed.add(name);
    } on FileSystemException {
      skipped.add(name);
    }
  }
  return {'removed': removed, 'skipped': skipped};
}

extension _StoragePanel on _OperationsPage {
  Future<List<RowData>> evidenceStorage() async {
    _allowed(
      p.basename(project) == project && !['', '.', '..'].contains(project),
    );
    final state = db.file.parent,
        root = Directory(p.join(state.path, 'evidence', project));
    final active = (await all('run'))
        .any((r) => !['passed', 'failed', 'cancelled'].contains(r['state']));
    final refs = [
      for (final row in await db.rows(
        "SELECT body FROM operations WHERE kind NOT IN ('retention','cleanup')",
      ))
        row['body'],
      for (final row in await db.rows('SELECT evidence FROM order_decisions'))
        row['evidence'],
    ].join(' ');
    final stamp = now;
    var rows = await _storageInventory(root, refs, active, stamp);
    int gain() =>
        rows.where((r) => r['reason'] == '').map((r) => r['size'] as int).sum;
    final cards = <RowData>[];
    if (op.isNotEmpty) {
      requireRole(adminOnly: true);
      if (op == 'preview') {
        final key = await keepVersion('retention', {
          'rows': rows,
          'time': stamp,
          'user': actor['name'],
        });
        cards.add(
          _report(
            'Admin Preview',
            rows,
            [
              for (final r in rows)
                "${r['name']} · ${r['reason'] == '' ? 'Removal' : r['reason']}",
            ],
            actions: [
              if (gain() > 0) _choice('Selection Remove Final', 'delete', key),
            ],
          ),
        );
      } else if (op == 'delete') {
        final old = await get('retention', ref);
        _allowed(
          old != null &&
              old['user'] == actor['name'] &&
              0 <= stamp - old['time'] &&
              stamp - old['time'] < 300 &&
              !reports.populated(await stored('usedPreview', ref)),
        );
        final outcome = await _cleanStorage(
          root,
          old!['rows'],
          rows,
          refs,
          active,
          stamp,
        );
        await save('usedPreview', ref, true);
        rows = await _storageInventory(root, refs, active, stamp);
        await keepVersion('cleanup', {
          ...outcome,
          'time': stamp,
          'user': actor['name'],
        });
      }
    }
    final groups = storageGroups(rows);
    cards.add(
      _report(
        'Identification folder · $project',
        {'project': project, 'groups': groups, 'files': rows, 'time': stamp},
        [
          ...groups.map(_literal),
          '${await _diskFree(state)} Byte free · ${gain()} Byte erasable · $stamp',
          'Only single .log and .tmp 30 Days',
        ],
        actions: [if (admin) _choice('Preview', 'preview')],
      ),
    );
    for (final event in (await all('cleanup')).take(5)) {
      cards.add(
        _report('Cleaning', event, [
          "Removed ${_literal(event['removed'])}",
          "Skipped ${_literal(event['skipped'])}",
        ]),
      );
    }
    return cards;
  }
}
