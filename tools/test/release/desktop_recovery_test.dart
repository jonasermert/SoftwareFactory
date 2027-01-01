import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import '../../release/desktop_recovery.dart';

void main() {
  test(
    'unsealed source, target or undo file cannot count as a recovery point',
    () async {
      final profile = await Directory.systemTemp.createTemp(
        'desktop-journals-',
      );
      addTearDown(() => profile.delete(recursive: true));
      final backups = await Directory('${profile.path}/backups').create();
      const stamp = '20261225-013000-abcdef12';
      const name = 'manual-$stamp.sqlite3';
      const safety = 'before-restore-$stamp.sqlite3';
      final source = File('${backups.path}/$name');
      final undo = File('${backups.path}/$safety');
      final target = File('${profile.path}/saved.sqlite3');
      const contents = 'standalone';
      final digest = sha256.convert(contents.codeUnits).toString();
      for (final file in [source, undo]) {
        await file.writeAsString(contents);
        await File(file.path.replaceFirst('.sqlite3', '.sha256'))
            .writeAsString(digest);
      }
      Future<Object> copy() => copyManualSnapshot(
        profile,
        {
          'integrity': true,
          'backups': [
            {'file': name, 'size': contents.length},
          ],
        },
        {},
        target,
      );
      Future<Object> verify() =>
          verifiedSafetyCopy(profile, {'safety': safety, 'signedOut': true});
      for (final file in [source, target, undo]) {
        final exercise = file == undo ? verify : copy;
        for (final suffix in ['-wal', '-journal', '-shm']) {
          final path = '${file.path}$suffix';
          final folder = await Directory(path).create();
          await expectLater(exercise(), throwsStateError);
          await folder.delete();
          if (!Platform.isWindows) {
            final link = await Link(path).create('${profile.path}/missing');
            await expectLater(exercise(), throwsStateError);
            await link.delete();
          }
          if (suffix != '-shm') {
            final journal = await File(path).writeAsString('pending');
            await expectLater(exercise(), throwsStateError);
            expect(await journal.readAsString(), 'pending');
            await journal.delete();
          }
          expect(target.existsSync(), isFalse);
        }
      }
      // A read-only opening may leave empty journals and a shared memory file.
      await File('${source.path}-wal').create();
      await File('${source.path}-shm').writeAsString('index');
      expect(await verify(), safety);
      expect(await copy(), (name, digest));
      expect(await target.readAsString(), contents);
    },
  );
  test('select only a new verified manual recovery point and preserve earlier copies', () async {
    final profile = await Directory.systemTemp.createTemp('upgrade-snapshots-');
    addTearDown(() => profile.delete(recursive: true));
    const first = 'manual-20261225-013000-00000001.sqlite3';
    const second = 'manual-20261225-013000-00000002.sqlite3';
    const third = 'manual-20261225-013000-00000003.sqlite3';
    final source = File('${profile.path}/backups/$second');
    await source.create(recursive: true);
    await source.writeAsString('later');
    final sidecar = File(source.path.replaceFirst('.sqlite3', '.sha256'));
    final digest = sha256.convert(await source.readAsBytes()).toString();
    await sidecar.writeAsString(digest);
    final target = File('${profile.path}/copy.sqlite3');
    Future<(String, String)> copy(
      List<String> names, {
      int size = 5,
      bool ok = true,
    }) => copyManualSnapshot(
      profile,
      {
        'integrity': ok,
        'backups': [
          for (final name in names) {'file': name, 'size': size},
        ],
      },
      {first},
      target,
    );
    for (final names in [
      [first],
      [second],
      [first, second, third],
      [first, second, second],
      [first, 'manual-../$second'],
    ]) {
      await expectLater(copy(names), throwsStateError);
    }
    await expectLater(copy([first, second], size: 4), throwsStateError);
    await expectLater(copy([first, second], ok: false), throwsStateError);
    await sidecar.writeAsString('0' * 64);
    await expectLater(copy([first, second]), throwsStateError);
    expect(target.existsSync(), isFalse);
    await sidecar.writeAsString(digest);
    expect(await copy([first, second]), (second, digest));
    expect(await target.readAsString(), 'later');
    await target.writeAsString('earlier');
    await expectLater(
      copy([second, first]),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.readAsString(), 'earlier');
  });
  test(
    'safety receipts require sign-out, a confined name and matching bytes',
    () async {
      final profile = await Directory.systemTemp.createTemp('safety-');
      addTearDown(() => profile.delete(recursive: true));
      const stem = 'before-restore-20261225-010101-abcdef12';
      const name = '$stem.sqlite3';
      final file = File('${profile.path}/backups/$name');
      await file.create(recursive: true);
      await file.writeAsString('synthetic snapshot');
      final sidecar = File('${profile.path}/backups/$stem.sha256');
      const receipt = {'signedOut': true, 'safety': name};
      Future<void> reject(Map value) =>
          expectLater(verifiedSafetyCopy(profile, value), throwsStateError);
      await reject(receipt);
      await sidecar.writeAsString(
        sha256.convert(await file.readAsBytes()).toString(),
      );
      expect(await verifiedSafetyCopy(profile, receipt), name);
      await reject({...receipt, 'signedOut': false});
      for (final other in [
        null,
        '../backups/$name',
        name.replaceFirst('before-restore', 'manual'),
      ]) {
        await reject({...receipt, 'safety': other});
      }
      await file.writeAsString('changed');
      await reject(receipt);
      if (!Platform.isWindows) {
        final external = await sidecar.rename('${profile.path}/external');
        await external.writeAsString(
          sha256.convert(await file.readAsBytes()).toString(),
        );
        await Link(sidecar.path).create(external.path);
        await reject(receipt);
      }
    },
  );

  test(
    'invalid restart counts never start the engine or change an installation',
    () async {
      for (final restarts in [0, -1, 21]) {
        await expectLater(
          verifyDesktopRecovery(
            File('missing'),
            root: Directory.current,
            restarts: restarts,
            reinstall: () async => fail('install'),
          ),
          throwsFormatException,
        );
      }
    },
  );
  test('upgrade rejects absent, malformed and repeated build identifiers before launch', () async {
    final temp = await Directory.systemTemp.createTemp('upgrade-');
    addTearDown(() => temp.delete(recursive: true));
    File marker(String name) => File('${temp.path}/$name/factory-commit.txt');
    final previous = File('${temp.path}/old/bin/engine');
    final candidate = File('${temp.path}/new/bin/engine');
    for (final file in [previous, candidate]) {
      await file.create(recursive: true);
    }
    await marker('new').writeAsString('a' * 40);
    for (final revision in [null, '', 'HEAD', 'a' * 40]) {
      if (revision != null) await marker('old').writeAsString(revision);
      await expectLater(
        verifyDesktopRecovery(candidate, root: temp, previous: previous),
        throwsStateError,
      );
    }
  });
  final exe = Platform.environment['FACTORY_DART_BINARY'];
  final previous = Platform.environment['FACTORY_PREVIOUS_ENGINE'];
  test(
    'upgrade the original profile and return on a detached backup with the previous engine',
    () async {
      final candidate = File(exe!).absolute;
      await verifyDesktopRecovery(
        candidate,
        root: candidate.parent.parent,
        previous: File(previous!).absolute,
      );
    },
    skip: exe == null || previous == null
        ? 'Requires two staged desktop engines'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    'compiled engine imports a verified detached backup and reopens the replacement profile',
    () async {
      var calls = 0;
      await verifyDesktopRecovery(
        File(exe!),
        root: Directory.current,
        reinstall: () async {
          calls++;
        },
      );
      expect(calls, 1);
    },
    skip: exe == null ? 'Requires FACTORY_DART_BINARY' : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
