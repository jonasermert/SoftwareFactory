import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('the Warp notice keeps the upstream MIT heading', () {
    final lines = File('docs/THIRD_PARTY_NOTICES.md').readAsLinesSync();
    final copyright = lines.indexWhere((line) => line.startsWith('Copyright'));
    expect(
      lines.sublist(0, copyright).where((line) => line.isNotEmpty).last,
      'MIT License',
    );
  });

  test(
    'the license is the complete Apache 2.0 text and the README names it',
    () {
      final license = File('LICENSE').readAsStringSync();
      expect(license.trimLeft(), startsWith('Apache License'));
      expect(license, contains('END OF TERMS AND CONDITIONS'));
      expect(
        File('README.md').readAsStringSync(),
        contains('[Apache License 2.0](LICENSE)'),
      );
    },
  );

  for (final name in ['SECURITY.md', 'CONTRIBUTING.md']) {
    test('$name is linked from the README and has working file links', () {
      expect(File('README.md').readAsStringSync(), contains('](docs/$name)'));
      final links = RegExp(r'\]\(([^)#:]+)(?:#[^)]*)?\)')
          .allMatches(File('docs/$name').readAsStringSync())
          .map((match) => match[1]!)
          .toSet();
      expect(links, isNotEmpty);
      for (final link in links) {
        expect(
          File(p.normalize(p.join('docs', link))).existsSync(),
          isTrue,
          reason: link,
        );
      }
    });
  }

  test('the contributor guide names the Flutter version used by CI', () {
    final version = RegExp(r"flutter-version: '([^']+)'")
        .firstMatch(File('.github/workflows/pure-dart.yml').readAsStringSync())!
        .group(1)!;
    expect(
      'Flutter $version'.allMatches(
        File('docs/CONTRIBUTING.md').readAsStringSync(),
      ),
      hasLength(2),
    );
  });
}
