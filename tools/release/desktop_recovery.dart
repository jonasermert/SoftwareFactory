import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:factory_core/desktop_probe.dart';
import 'package:path/path.dart' as p;

void _require(bool condition, String step) {
  if (!condition) throw StateError('Desktop recovery failed at $step');
}

// A digest of the main file alone cannot cover pending SQLite writes.
// Check independently of the engine, including the detached destination.
Future<void> _requireSealed(File file) async {
  for (final suffix in ['-wal', '-journal', '-shm']) {
    final path = '${file.path}$suffix';
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) continue;
    _require(
      type == FileSystemEntityType.file &&
          (suffix == '-shm' || await File(path).length() == 0),
      'unsealed SQLite file',
    );
  }
}

Future<String> _digest(File file) async {
  _require(
    await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.file,
    'regular file',
  );
  await _requireSealed(file);
  final digest = await sha256.bind(file.openRead()).first;
  await _requireSealed(file);
  return digest.toString();
}

/// Inspect only closed engine profiles, where the database is self-contained.
Future<String> closedProfileDigest(Directory profile) async {
  _require(
    await FileSystemEntity.type(profile.path, followLinks: false) ==
        FileSystemEntityType.directory,
    'profile directory',
  );
  return _digest(File(p.join(profile.path, 'board.sqlite3')));
}

/// Validate the exact safety copy returned by the desktop transaction before
/// asking the engine to read it. Never follow a path supplied in a reply.
Future<String> verifiedSafetyCopy(Directory profile, Map reply) async {
  final name = reply['safety'];
  _require(
    reply['signedOut'] == true &&
        name is String &&
        RegExp(r'^before-restore-\d{8}-\d{6}-[a-f0-9]{8}\.sqlite3$')
            .hasMatch(name),
    'safety receipt',
  );
  final folder = Directory(p.join(profile.path, 'backups'));
  _require(
    await FileSystemEntity.type(folder.path, followLinks: false) ==
        FileSystemEntityType.directory,
    'safety folder',
  );
  final file = File(p.join(folder.path, name));
  final manifest = File(p.setExtension(file.path, '.sha256'));
  _require(
    await FileSystemEntity.type(manifest.path, followLinks: false) ==
            FileSystemEntityType.file &&
        await manifest.length() == 64 &&
        await _digest(file) == await manifest.readAsString(),
    'safety manifest',
  );
  return name;
}

/// Select the one newly created snapshot, independent of inventory order or
/// timestamp precision. Leave every previous recovery point in place.
Future<(String, String)> verifiedManualSnapshot(
  Directory profile,
  Map inventory,
  Set<String> earlier,
) async {
  final entries = (inventory['backups'] as List)
      .where((row) => (row['file'] as String).startsWith('manual-'))
      .toList();
  final names = entries.map((row) => row['file'] as String).toSet();
  _require(
    inventory['integrity'] == true &&
        names.containsAll(earlier) &&
        names.length == entries.length &&
        names.length == earlier.length + 1,
    'new manual snapshot',
  );
  final name = names.difference(earlier).single;
  final item = entries.singleWhere((row) => row['file'] == name);
  final folder = Directory(p.join(profile.path, 'backups'));
  _require(
    RegExp(r'^manual-\d{8}-\d{6}-[a-f0-9]{8}\.sqlite3$').hasMatch(name) &&
        await FileSystemEntity.type(folder.path, followLinks: false) ==
            FileSystemEntityType.directory &&
        item['size'] is int &&
        item['size'] > 0,
    'backup entry',
  );
  final file = File(p.join(folder.path, name));
  final digest = await _digest(file);
  final manifest = File(p.setExtension(file.path, '.sha256'));
  _require(
    await file.length() == item['size'] &&
        await FileSystemEntity.type(manifest.path, followLinks: false) ==
            FileSystemEntityType.file &&
        await manifest.length() == 64 &&
        await manifest.readAsString() == digest,
    'manual snapshot manifest',
  );
  return (name, digest);
}

Future<(String, String)> copyManualSnapshot(
  Directory profile,
  Map inventory,
  Set<String> earlier,
  File destination,
) async {
  final (name, digest) = await verifiedManualSnapshot(
    profile,
    inventory,
    earlier,
  );
  final file = File(p.join(profile.path, 'backups', name));
  await _requireSealed(destination);
  await destination.create(exclusive: true);
  await file.copy(destination.path);
  await _requireSealed(file);
  _require(await _digest(destination) == digest, 'snapshot copy');
  return (name, digest);
}

Future<String> engineRevision(File launcher) async {
  final marker = File(
    p.join(launcher.absolute.parent.parent.path, 'factory-commit.txt'),
  );
  _require(
    await FileSystemEntity.type(marker.path, followLinks: false) ==
        FileSystemEntityType.file,
    'packaged revision marker',
  );
  final revision = (await marker.readAsString()).trim();
  _require(RegExp(r'^[a-f0-9]{40}$').hasMatch(revision), 'packaged revision');
  return revision;
}

/// Exercise the real compiled process on fresh temporary profiles only.
/// The callback runs after shutdown, with the original profile closed and
/// a checked snapshot outside it. No operator credentials or data are used.
Future<void> verifyDesktopRecovery(
  File executable, {
  required Directory root,
  Future<void> Function()? reinstall,
  int restarts = 2,
  File? previous,
}) async {
  if (restarts < 1 || restarts > 20) {
    throw const FormatException('Expected 1–20 restarts');
  }
  if (previous != null) {
    final oldRevision = await engineRevision(previous);
    final nextRevision = await engineRevision(executable);
    _require(oldRevision != nextRevision, 'distinct build revisions');
    _require(
      !await FileSystemEntity.identical(previous.path, executable.path),
      'distinct launchers',
    );
  }
  final temp = await Directory.systemTemp.createTemp('desktop recovery ');
  final random = Random.secure();
  Map<String, String> credentials() => {
    'name': 'admin',
    'password': base64Url.encode(List.generate(32, (_) => random.nextInt(256))),
  };
  final original = credentials(), fresh = credentials();
  final source = Directory(p.join(temp.path, 'original'));
  final destination = Directory(p.join(temp.path, 'new profile'));
  final detached = File(p.join(temp.path, 'saved.sqlite3'));
  final latest = File(p.join(temp.path, 'before-upgrade.sqlite3'));
  Future<void> session(
    Directory profile,
    Future<void> Function(DesktopProbe) exercise, {
    bool baseline = false,
  }) async {
    final binary = baseline && previous != null ? previous : executable;
    final engine = await DesktopProbe.launch(
      [binary.absolute.path, 'desktop'],
      profile,
      root: binary == executable ? root : binary.absolute.parent.parent,
    );
    try {
      await exercise(engine);
    } finally {
      await engine.close();
    }
  }

  Future<String> board(DesktopProbe engine) async {
    final snapshot = await engine.call('snapshot');
    return jsonEncode({
      for (final key in ['tasks', 'milestones', 'views'])
        key: snapshot[key] as List,
    });
  }

  try {
    await source.create();
    late String expected, beforeUpgrade, sum, latestSum;
    late String planToken;
    const project = 'demobooks';
    // Exercise the candidate even when rollback uses an older engine.
    // Leave the original pair intact and use a separate disposable copy.
    Future<void> checkManifest(DesktopProbe engine) async {
      final backups = Directory(p.join(source.path, 'backups'));
      const name = 'manual-20000101-000000-00000000.sqlite3';
      final copy = File(p.join(backups.path, name));
      await copy.create(exclusive: true);
      await detached.copy(copy.path);
      final blocked = Directory(p.setExtension(copy.path, '.sha256'));
      Future<void> reject() async {
        await engine.expectStatus('storage', 400, {
          'action': 'restore',
          'file': name,
          'confirm': true,
        });
        _require(await board(engine) == beforeUpgrade, 'blocked backup');
      }

      await blocked.create();
      try {
        await reject();
        _require(
          await blocked.exists() && await _digest(copy) == sum,
          'preserved malformed pair',
        );
      } finally {
        await blocked.delete();
      }
      // Even a matching manifest cannot make an unsealed copy restorable.
      final manifest = await File(blocked.path).create(exclusive: true);
      await manifest.writeAsString(sum);
      for (final suffix in ['-wal', '-journal']) {
        final journal = await File('${copy.path}$suffix')
            .create(exclusive: true);
        await journal.writeAsString('pending');
        await reject();
        _require(await journal.readAsString() == 'pending', 'retained journal');
        await journal.delete();
        _require(
          await _digest(copy) == sum && await manifest.readAsString() == sum,
          'retained backup pair',
        );
      }
      await manifest.delete();
      await copy.delete();
    }

    await session(source, (engine) async {
      await engine.expectStatus('snapshot', 401);
      await engine.call('setup', original);
      await engine.call('tasks', {
        'project': project,
        'title': 'Before backup',
      });
      await engine.call('tasks', {
        'id': 1,
        'revision': 1,
        'comment': 'Retained note',
      });
      final plan = await engine.call('tasks', {
        'action': 'saveMilestone',
        'project': project,
        'milestone': null,
        'token': null,
        'goal': 'Übergabe · 受入',
        'start': '2028-02-29',
        'end': '2028-03-01',
        'cards': [
          {'id': 1, 'revision': 2},
        ],
      });
      planToken = plan['milestones'].single['token'];
      final saved = await engine.call('tasks', {
        'action': 'saveView',
        'view': null,
        'revision': null,
        'name': 'Meine Übergabe',
        'filters': {
          'project': project,
          'milestone': '1',
          'sort': 'due',
          'priority': '',
          'search': '',
          'agent': '',
          'archive': false,
          'overdue': false,
          'blocked': false,
        },
      });
      final view = saved['views'].single;
      final selected = await engine.call('tasks', {
        'action': 'defaultView',
        'view': view['id'],
        'revision': view['revision'],
      });
      expected = await board(engine);
      _require(
        expected.contains('Retained note') &&
            selected['views'].single['startup'] == true &&
            selected['views'].single['filters']['milestone'] == '1' &&
            selected['tasks'].single['milestone'] == 1 &&
            selected['tasks'].single['revision'] == 3,
        'initial comment, milestone and startup view',
      );
      final info = await engine.call('storage', {'action': 'backup'});
      final (firstName, firstDigest) = await copyManualSnapshot(
        source,
        info,
        {},
        detached,
      );
      sum = firstDigest;
      final graph = await engine.call('tasks', {
        'project': project,
        'title': 'After backup',
        'dependsOn': [1],
      });
      _require(
        (graph['tasks'] as List)
                .singleWhere((r) => r['id'] == 2)['blockers']
                .single ==
            1,
        'blocked successor',
      );
      beforeUpgrade = await board(engine);
      _require(beforeUpgrade != expected, 'post-backup change');
      final (_, digest) = await copyManualSnapshot(
        source,
        await engine.call('storage', {'action': 'backup'}),
        {firstName},
        latest,
      );
      latestSum = digest;
      _require(latestSum != sum, 'distinct recovery points');
      if (previous == null) await checkManifest(engine);
    }, baseline: true);
    if (previous != null) {
      // Only the candidate opens the upgraded profile. The previous binary
      // returns on a fresh profile using the detached pre-upgrade snapshot.
      late String changed;
      await session(source, (engine) async {
        await engine.expectStatus('snapshot', 401);
        await engine.call('login', original);
        _require(await board(engine) == beforeUpgrade, 'upgrade retention');
        await checkManifest(engine);
        await engine.call('tasks', {
          'id': 1,
          'revision': 3,
          'comment': 'After upgrade',
        });
        changed = await board(engine);
        _require(
          changed.contains('After upgrade') &&
              changed.contains('Retained note') &&
              changed.contains('After backup'),
          'candidate write',
        );
      });
      await session(source, (engine) async {
        await engine.expectStatus('snapshot', 401);
        await engine.call('login', original);
        await engine.expectStatus('tasks', 409, {
          'id': 1,
          'revision': 3,
          'comment': 'stale',
        });
        await engine.expectStatus('tasks', 409, {
          'action': 'closeMilestone',
          'project': project,
          'milestone': 1,
          'token': planToken,
          'confirm': true,
          'target': null,
          'targetToken': null,
        });
        _require(await board(engine) == changed, 'candidate restart');
      });
    }
    final database = File(p.join(source.path, 'board.sqlite3'));
    final initial = await _digest(database);
    await reinstall?.call();
    _require(
      await _digest(database) == initial &&
          await _digest(detached) == sum &&
          await _digest(latest) == latestSum,
      'profile retention',
    );
    await destination.create();
    late String safety, replacement;
    await session(destination, (engine) async {
      final setup = await engine.expectStatus('snapshot', 401);
      _require(setup['error'] == 'setup', 'fresh profile');
      await engine.call('setup', fresh);
      await engine.call('tasks', {
        'project': 'demobooks',
        'title': 'Replacement profile',
      });
      replacement = await board(engine);
      final corrupt = await File(p.join(temp.path, 'broken.sqlite3'))
          .writeAsString('invalid');
      await engine.expectStatus('storage', 400, {
        'action': 'import',
        'file': corrupt.path,
        'confirm': true,
      });
      await engine.expectStatus('storage', 400, {
        'action': 'import',
        'file': detached.path,
      });
      _require(await board(engine) == replacement, 'failed import rollback');
      final restored = await engine.call('storage', {
        'action': 'import',
        'file': detached.path,
        'confirm': true,
      });
      safety = await verifiedSafetyCopy(destination, restored);
      await engine.expectStatus('snapshot', 401);
      await engine.expectStatus('login', 401, fresh);
      await engine.call('login', original);
      _require(await board(engine) == expected, 'restored snapshot');
    }, baseline: true);
    // Prove the automatic pre-restore copy survives shutdown. Undo the
    // import and then redo it using the second safety copy, not the original
    // detached file. Each replacement must retire the previous credentials.
    await session(destination, (engine) async {
      await engine.expectStatus('snapshot', 401);
      await engine.call('login', original);
      await engine.expectStatus('storage', 400, {
        'action': 'restore',
        'file': safety,
      });
      _require(await board(engine) == expected, 'cancelled reversal');
      Future<String> restore(
        String file,
        Map retired,
        Map active,
        String rows,
      ) async {
        final reply = await engine.call('storage', {
          'action': 'restore',
          'file': file,
          'confirm': true,
        });
        final next = await verifiedSafetyCopy(destination, reply);
        _require(next != file, 'distinct safety copy');
        await engine.expectStatus('snapshot', 401);
        await engine.expectStatus('login', 401, retired);
        await engine.call('login', active);
        _require(await board(engine) == rows, 'safety snapshot rows');
        return next;
      }

      final redo = await restore(safety, original, fresh, replacement);
      await restore(redo, fresh, original, expected);

      // The first recovery point intentionally excludes the later card.
      // Return to the exact last state before opening the candidate.
      final rollback = await engine.call('storage', {
        'action': 'import',
        'file': latest.path,
        'confirm': true,
      });
      await verifiedSafetyCopy(destination, rollback);
      await engine.expectStatus('snapshot', 401);
      await engine.call('login', original);
      _require(await board(engine) == beforeUpgrade, 'pre-upgrade rollback');
    }, baseline: true);
    for (var i = 0; i < restarts; i++) {
      await session(destination, (engine) async {
        await engine.expectStatus('snapshot', 401);
        await engine.call('login', original);
        _require(await board(engine) == beforeUpgrade, 'restart $i');
        _require(
          (await engine.call('storage', {'action': 'status'}))['integrity'] ==
              true,
          'integrity',
        );
      }, baseline: true);
    }
    _require(
      await _digest(database) == initial &&
          await _digest(detached) == sum &&
          await _digest(latest) == latestSum,
      'preserve sources',
    );
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  final (previous, executable) = switch (args) {
    [final binary, _] => (null, File(binary).absolute),
    ['upgrade', final old, final binary, _] => (
      File(old).absolute,
      File(binary).absolute,
    ),
    _ => throw const FormatException(
      '[upgrade PREVIOUS_ENGINE] PACKAGED_ENGINE RESTARTS',
    ),
  };
  await verifyDesktopRecovery(
    executable,
    root: executable.parent.parent,
    restarts: int.parse(args.last),
    previous: previous,
  );
  if (previous != null) {
    stdout.writeln('Upgrade, candidate restart and rollback passed.');
  }
  stdout.writeln(
    'Desktop recovery and ${args.last} restarts passed. No installer invoked.',
  );
}
