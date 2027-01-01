import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../windows/windows_archive.dart';
import '../../windows/windows_distribution.dart' show digest;
import '../../windows/windows_release.dart' as rc;
import '../../windows/windows_resources.dart';
import '../../windows/windows_stage.dart';

void main() {
  final revision = 'a' * 40;
  late Directory root, release;
  File file(String name) => File(p.join(root.path, name));
  setUp(() {
    root = Directory.systemTemp.createTempSync('native windows ');
    release = Directory(p.join(root.path, 'release'));
    addTearDown(() => root.delete(recursive: true));
  });
  Future<void> prepare({
    String? commit,
    String? extra,
    String? damaged,
    String? corruptPayload,
    bool large = false,
    bool empty = false,
    bool duplicate = false,
    bool omit = false,
  }) async {
    final archive = Archive()
      ..addFile(ArchiveFile.directory('./'))
      ..addFile(ArchiveFile.directory('./engine/'))
      ..addFile(ArchiveFile.directory('./data/'));
    for (final name in [
      './SoftwareFactory.exe',
      './flutter_windows.dll',
      './data/app.so',
      './data/icudtl.dat',
      './data/flutter_assets/FontManifest.json',
      './data/flutter_assets/packages/factory_dashboard/assets/fonts/Geist.ttf',
      './data/flutter_assets/packages/factory_dashboard/assets/fonts/GeistMono.ttf',
      './data/flutter_assets/packages/factory_dashboard/assets/fonts/OFL.txt',
      for (final name in windowsEngineResources) './engine/$name',
      if (!omit) './engine/bin/factory_server.exe',
      './engine/factory-commit.txt',
      if (extra != null) extra,
    ]) {
      if (name.endsWith('/')) {
        archive.addFile(ArchiveFile.directory(name));
        continue;
      }
      if (name == damaged && !empty) continue;
      final bytes = name == damaged
          ? <int>[]
          : utf8.encode(
              name.endsWith('commit.txt') ? commit ?? revision : 'test bytes',
            );
      if (large && name == './data/app.so') {
        archive.addFile(
          ArchiveFile.string(name, 'compressed payload' * 100000)
            ..compression = CompressionType.deflate,
        );
      } else if (name == corruptPayload) {
        archive.addFile(
          ArchiveFile.string(name, 'stored test component')
            ..compression = CompressionType.none,
        );
      } else {
        archive.addFile(ArchiveFile(name, bytes.length, bytes));
      }
    }
    final output = OutputMemoryStream();
    final encoder = ZipEncoder()..startEncode(output);
    for (final entry in archive) {
      encoder.add(entry);
      if (duplicate && entry.name == './data/app.so') encoder.add(entry);
    }
    encoder.endEncode();
    final zip = output.getBytes();
    if (corruptPayload != null) {
      // Simulate damage before the outer digest is generated. Leave the ZIP
      // headers, sizes and checksum of the original member untouched.
      final index = latin1.decode(zip).indexOf('stored test component');
      expect(index, greaterThan(0));
      zip[index] ^= 1;
    }
    file(nativeZip).writeAsBytesSync(zip);
    file(nativeInstaller).writeAsStringSync('verified test data');
    file(rc.sums).writeAsStringSync(
      '${await digest(file(nativeZip))}  $nativeZip\n${await digest(file(nativeInstaller))}  $nativeInstaller\n',
    );
  }

  test(
    'verify a compressed component spanning multiple output buffers',
    () async {
      await prepare(large: true);
      await stageWindows(root, release, revision);
      expect(
        await digest(File(p.join(release.path, rc.portable))),
        await digest(file(nativeZip)),
      );
    },
  );

  for (final name in [
    './engine/bin/factory_server.exe',
    './data/app.so',
    './data/flutter_assets/extra.txt',
  ]) {
    test('reject corrupt $name even when the outer manifest matches', () async {
      await prepare(
        extra: name.endsWith('extra.txt') ? name : null,
        corruptPayload: name,
      );
      await expectLater(
        stageWindows(root, release, revision),
        throwsStateError,
      );
      expect(root.listSync().whereType<Directory>(), isEmpty);
    });
  }

  test('unlabelled local builds cannot be staged as a clean commit', () async {
    await prepare(commit: '');
    await verifyWindowsArchive(file(nativeZip), '');
    await expectLater(stageWindows(root, release, revision), throwsStateError);
    expect(root.listSync().whereType<Directory>(), isEmpty);
  });

  test('reject identical ZIP names before decoding can hide them', () async {
    await prepare(duplicate: true);
    await expectLater(stageWindows(root, release, revision), throwsStateError);
    expect(root.listSync().whereType<Directory>(), isEmpty);
  });

  test(
    'stage both native artifacts unchanged under the public update contract',
    () async {
      await prepare();
      await stageWindows(root, release, revision);
      final command = await rc.publication('.', revision, release.path, digest);
      expect(
        command,
        containsAll([
          for (final name in [rc.installer, rc.portable, rc.sums])
            '${release.path}/$name',
        ]),
      );
      expect(
        await digest(file(nativeZip)),
        await digest(File(p.join(release.path, rc.portable))),
      );
      expect(
        await digest(file(nativeInstaller)),
        await digest(File(p.join(release.path, rc.installer))),
      );
      await expectLater(
        stageWindows(root, release, revision),
        throwsStateError,
      );
    },
  );
  for (final scenario in [
    'old commit',
    'wrong engine',
    'mixed payload',
    'bad digest',
    'unexpected path',
    'case collision',
  ]) {
    test('reject $scenario and leave no partial release', () async {
      await prepare(
        commit: scenario == 'old commit' ? 'b' * 40 : null,
        omit: scenario == 'wrong engine',
        extra: switch (scenario) {
          'mixed payload' => 'engine/FactoryEngine.exe',
          'unexpected path' => '../escape',
          'case collision' => 'ENGINE/bin/factory_server.exe',
          _ => null,
        },
      );
      if (scenario == 'bad digest')
        file(nativeInstaller).writeAsStringSync('changed');
      await expectLater(
        stageWindows(root, release, revision),
        throwsStateError,
      );
      expect(root.listSync().whereType<Directory>(), isEmpty);
    });
  }
  for (final name in [
    './data/app.so',
    './data/icudtl.dat',
    './data/flutter_assets/FontManifest.json',
    './engine/config/projects.yaml',
    './engine/config/settings.yaml',
    './engine/factory/factory.yaml',
    './engine/factory/workers/qa/worker.md',
    './engine/campaigns/regression-pilot.yaml',
    './engine/apps/factory_windows/pubspec.yaml',
  ]) {
    for (final empty in [true, false]) {
      test('reject ${empty ? "empty" : "missing"} $name', () async {
        await prepare(damaged: name, empty: empty);
        await expectLater(
          stageWindows(root, release, revision),
          throwsStateError,
        );
        expect(root.listSync().whereType<Directory>(), isEmpty);
      });
    }
  }
  for (final path in [
    '../outside/',
    'engine/bin/factory_server.exe/',
    'SoftwareFactory.exe/child',
    'engine/FactoryEngine.exe.',
    'engine/aux.txt',
    'engine/config/local.env',
    'engine/factory/workers/local/worker.md',
    'engine/campaigns/private.json',
    'data/COM1.log',
    'data/extra ',
    'data/bad?.dat',
    'empty.DLL',
  ]) {
    test('reject Windows archive conflict $path', () async {
      await prepare(extra: path, damaged: 'empty.DLL', empty: true);
      await expectLater(
        stageWindows(root, release, revision),
        throwsStateError,
      );
      expect(root.listSync().whereType<Directory>(), isEmpty);
    });
  }
}
