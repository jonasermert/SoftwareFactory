import 'dart:io';

import 'package:factory_core/src/git_origin.dart';
import 'package:test/test.dart';

void main() {
  const expected = 'sample_apps/Demo';
  test('accepts supported GitHub URL forms', () {
    for (final url in [
      'https://github.com/sample_apps/demo.git',
      'git@github.com:sample_apps/Demo',
      'ssh://git@github.com/sample_apps/Demo.git',
    ]) {
      expect(matchesGitOrigin(url, expected), isTrue);
    }
  });
  test('rejects foreign hosts, owners and additional paths', () {
    for (final url in [
      'https://github.com.evil.example/sample_apps/Demo',
      'https://github.com/other/Demo',
      'https://github.com/sample_apps/Demo/extra',
      'https://github.com/sample_apps/Demo?x=1',
    ]) {
      expect(matchesGitOrigin(url, expected), isFalse);
    }
  });
  test(
    'validates local checkout and rejects a different push origin',
    () async {
      final root = await Directory.systemTemp.createTemp('factory-origin-');
      addTearDown(() => root.delete(recursive: true));
      Future<void> git(List<String> args) async {
        final result = await Process.run(
          'git',
          args,
          workingDirectory: root.path,
        );
        expect(result.exitCode, 0, reason: result.stderr.toString());
      }

      await git(['init']);
      await git([
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/Demo',
      ]);
      await verifyGitOrigin(root, expected);
      final nested = await Directory('${root.path}/nested').create();
      await expectLater(
        verifyGitOrigin(nested, expected),
        throwsFormatException,
      );
      await git([
        'remote',
        'set-url',
        '--push',
        'origin',
        'https://github.com/other/Demo',
      ]);
      await expectLater(verifyGitOrigin(root, expected), throwsFormatException);
    },
  );
}
