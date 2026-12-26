import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:factory_server/factory_server.dart';
import 'package:factory_core/web_manifest.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  const version = '2.0.0-rc.10';
  const cli = 'packages/factory_cli/pubspec.yaml';
  const dashboard = 'apps/factory_dashboard';
  late Directory temp, root, output;
  late String head;

  File fixture(String path, String content) {
    final file = File(p.join(root.path, path));
    file.parent.createSync(recursive: true);
    return file..writeAsStringSync(content);
  }

  String git(List<String> args) {
    final result = Process.runSync('git', [
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.invalid',
      '-c',
      'commit.gpgsign=false',
      ...args,
    ], workingDirectory: root.path);
    expect(result.exitCode, 0, reason: result.stderr.toString());
    return result.stdout.toString().trim();
  }

  setUp(() {
    temp = Directory(
      Directory.systemTemp
          .createTempSync('candidate test ')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => temp.delete(recursive: true));
    root = Directory(p.join(temp.path, 'trusted checkout'))..createSync();
    output = Directory(p.join(temp.path, 'destination', 'candidate'));
    git(['init', '-q']);
    fixture('VERSION', '$version\n');
    fixture('docs/releases/$version.md', 'Reviewed notes.\n');
    fixture('.gitignore', '/apps/factory_dashboard/build/\n');
    for (final name in [cli, '$dashboard/pubspec.yaml']) {
      fixture(name, 'name: sample\nversion: $version\n');
    }
    git(['add', '.']);
    git(['commit', '-qm', 'Initial']);
    head = git(['rev-parse', 'HEAD']);
  });

  Future<void> pack({
    Directory? destination,
    bool native = false,
    String assetVersion = version,
    String? missing,
    void Function()? during,
  }) => buildLocalCandidate(
    root,
    destination ?? output,
    flutterWeb: native,
    binaryName: 'factory-linux-x86_64',
    platform: 'Linux test',
    build: (stage, binary, actual) async {
      expect(actual, version);
      expect(p.isWithin(stage.path, binary.path), isTrue);
      binary.writeAsStringSync('compiled artifact');
      if (native) {
        for (final name in [
          ...requiredFlutterAssets,
          'flutter.js.map',
          'version.json',
        ]) {
          if (name == missing) continue;
          final file = File(p.join(stage.path, 'build', 'web', name))
            ..createSync(recursive: true);
          file.writeAsStringSync(
            name == 'version.json'
                ? jsonEncode({
                    'version': assetVersion,
                    'package_name': 'factory_dashboard',
                  })
                : 'asset $name',
          );
        }
        during?.call();
        return;
      }
      for (final name in [
        ...requiredWebFiles,
        '.private',
        'assets/extra.css',
      ]) {
        if (name != missing)
          fixture('$dashboard/build/web/$name', 'asset $name');
      }
      during?.call();
    },
  );

  test(
    'Flutter candidate binds every asset to a fresh build and omits maps',
    () async {
      fixture('$dashboard/build/web/stale', 'old client');
      await pack(native: true);
      File file(String name) => File(p.join(output.path, name));
      final manifest = jsonDecode(file('manifest.json').readAsStringSync());
      expect(manifest['schema'], 'factory.candidate.v2');
      final web = file('dashboard-$version.zip');
      final archive = ZipDecoder().decodeBytes(web.readAsBytesSync());
      expect(
        archive.files.map((e) => e.name),
        unorderedEquals({...requiredFlutterAssets, 'version.json'}),
      );
      final metadata = jsonDecode(
        utf8.decode(archive.findFile('version.json')!.content),
      );
      expect(metadata['commit'], head);
      expect(
        metadata['hashes']['main.dart.js'],
        sha256.convert(utf8.encode('asset main.dart.js')).toString(),
      );
      // Replacing an asset and regenerating only the outer checksum must fail.
      archive.addFile(ArchiveFile.string('main.dart.js', 'changed bytes'));
      web.writeAsBytesSync(ZipEncoder().encode(archive));
      final sums = file('SHA256SUMS');
      sums.writeAsStringSync(
        sums.readAsStringSync().replaceFirst(
          RegExp(r'^[0-9a-f]{64}  dashboard-', multiLine: true),
          '${sha256.convert(web.readAsBytesSync())}  dashboard-',
        ),
      );
      await expectLater(
        inspectBundle(output, head, version),
        throwsFormatException,
      );
    },
  );
  test(
    'missing renderer or mismatched metadata never becomes a candidate',
    () async {
      await expectLater(
        pack(native: true, missing: 'canvaskit/canvaskit.wasm'),
        throwsFormatException,
      );
      await expectLater(
        pack(native: true, assetVersion: '0.0.0'),
        throwsFormatException,
      );
      expect(output.parent.listSync(), isEmpty);
    },
  );

  test(
    'v1 metadata, archive, release notes and checksums survive verification',
    () async {
      await pack();
      File file(String name) => File(p.join(output.path, name));
      expect(
        (await inspectBundle(output, head, version))['integrity'],
        'passed',
      );
      expect(jsonDecode(file('manifest.json').readAsStringSync()), {
        'binary': 'factory-linux-x86_64',
        'status': 'candidate',
        'head': head,
        'version': version,
        'platform': 'Linux test',
      });
      expect(file('RELEASE.md').readAsStringSync(), 'Reviewed notes.\n');
      expect(
        ZipDecoder()
            .decodeBytes(file('dashboard-$version.zip').readAsBytesSync())
            .files
            .map((f) => f.name),
        unorderedEquals([...requiredWebFiles, 'assets/extra.css']),
      );
      expect(output.parent.listSync(), hasLength(1));
      expect(git(['status', '--porcelain']), isEmpty);
      expect(git(['tag']), isEmpty);
    },
  );

  test(
    'missing web entry and failed command leave no candidate or staging files',
    () async {
      await expectLater(pack(missing: 'Status.js'), throwsFormatException);
      await expectLater(
        pack(during: () => throw const ProcessException('flutter', [])),
        throwsA(isA<ProcessException>()),
      );
      expect(output.parent.listSync(), isEmpty);
    },
  );

  test('dirty and inconsistent inputs never start the build', () async {
    var count = 0;
    fixture(cli, 'version: 3.0.0\n');
    await expectLater(pack(during: () => count++), throwsFormatException);
    git(['commit', '-qam', 'Version drift']);
    await expectLater(pack(during: () => count++), throwsFormatException);
    expect(count, 0);
    expect(output.parent.existsSync(), isFalse);
  });

  test(
    'new untracked input or changed clean revision invalidates the run',
    () async {
      await expectLater(
        pack(during: () => fixture('late', 'untracked')),
        throwsFormatException,
      );
      git(['add', 'late']);
      git(['commit', '-qm', 'Changed']);
      await expectLater(
        pack(during: () => git(['commit', '--allow-empty', '-qm', 'Moved'])),
        throwsFormatException,
      );
      expect(output.parent.listSync(), isEmpty);
    },
  );

  test(
    'existing outputs and concurrent destination creation never get replaced',
    () async {
      output.createSync(recursive: true);
      await expectLater(pack(), throwsFormatException);
      final second = Directory(p.join(temp.path, 'other'));
      await expectLater(
        pack(destination: second, during: () => second.createSync()),
        throwsA(isA<Denied>()),
      );
      expect(second.listSync(), isEmpty);
      expect(output.listSync(), isEmpty);
    },
  );

  test('refuses nested checkout paths before creating parents', () async {
    await expectLater(
      pack(destination: Directory(p.join(root.path, 'created', 'out'))),
      throwsFormatException,
    );
    expect(Directory(p.join(root.path, 'created')).existsSync(), isFalse);
  });

  test(
    'linked parent into checkout and linked web files are rejected',
    () async {
      final link = Link(p.join(temp.path, 'redirect'))..createSync(root.path);
      await expectLater(
        pack(destination: Directory(p.join(link.path, 'created', 'out'))),
        throwsFormatException,
      );
      expect(Directory(p.join(root.path, 'created')).existsSync(), isFalse);
      await expectLater(
        pack(
          during: () {
            Link(p.join(root.path, dashboard, 'build', 'web', 'leak'))
                .createSync(p.join(root.path, 'VERSION'));
          },
        ),
        throwsA(isA<CheckFailure>()),
      );
      expect(output.parent.listSync(), isEmpty);
    },
    skip: Platform.isWindows
        ? 'Creating symlinks requires a Windows privilege'
        : false,
  );
}
