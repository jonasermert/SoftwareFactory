import 'dart:io';

import 'package:test/test.dart';

import '../../windows/windows_release.dart' as rc;
import '../../windows/windows_distribution.dart' show digest;
import '../../windows/windows_probe.dart' show checkWindow;

void main() {
  final sha = '3' * 40;
  late Directory staging;
  File artifact(String name) => File('${staging.path}/$name');
  setUp(() async {
    staging = await Directory.systemTemp.createTemp('rc-test-');
    addTearDown(() => staging.delete(recursive: true));
    final sums = StringBuffer();
    for (final name in [rc.installer, rc.portable]) {
      final file = artifact(name)..writeAsStringSync(name);
      sums.writeln('${await digest(file)}  $name');
    }
    artifact(rc.sums).writeAsStringSync(sums.toString());
  });
  Future<List<String>> plan() => rc.publication('.', sha, staging.path, digest);
  test(
    'fixed non-latest prerelease with exactly two binaries and checksums',
    () async {
      expect(await plan(), [
        'release',
        'create',
        'windows-v2.0.0-rc.11',
        '--repo',
        'jonasermert/softwarefactory',
        '--target',
        sha,
        '--prerelease',
        '--latest=false',
        '--title',
        'Software Factory for Windows · 2.0.0-rc.11',
        '--notes-file',
        './docs/releases/windows-v2.0.0-rc.11.md',
        for (final name in [rc.installer, rc.portable, rc.sums])
          artifact(name).path,
      ]);
    },
  );
  test('rejects wrong revision, missing notes, and wrong RC', () {
    expect(() => rc.validateSource('.', 'main'), throwsStateError);
    expect(() => rc.validateSource(staging.path, sha), throwsStateError);
    artifact('docs/releases/${rc.tag}.md').createSync(recursive: true);
    artifact('apps/factory_windows/pubspec.yaml')
      ..createSync(recursive: true)
      ..writeAsStringSync('version: 2.0.0-rc.110');
    expect(() => rc.validateSource(staging.path, sha), throwsStateError);
  });
  for (final name in [rc.installer, rc.portable, rc.sums]) {
    test('rejects changed or missing $name', () async {
      artifact(name).writeAsStringSync('changed', mode: FileMode.append);
      await expectLater(plan(), throwsStateError);
      artifact(name).deleteSync();
      await expectLater(plan(), throwsStateError);
    });
  }
  if (!Platform.isWindows)
    test('window probe requires Windows', () async {
      await expectLater(checkWindow(staging), throwsUnsupportedError);
    });
}
