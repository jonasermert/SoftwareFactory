import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

import '../../windows/windows_acceptance.dart' show parseObserver;

// Windows checkouts may use CRLF.
String guide(String name) =>
    File('docs/$name.md').readAsStringSync().replaceAll('\r\n', '\n');

void main() {
  test('the Windows guide observes the Dart installation on hardware', () {
    const prefix = 'dart run tools/windows/windows_acceptance.dart ';
    final command = const LineSplitter()
        .convert(guide('platforms/platform-acceptance'))
        .singleWhere((line) => line.startsWith(prefix));
    final flags = command.substring(prefix.length).split(' ');
    expect(parseObserver(flags), 'hardware');
  });

  test(
    'the guide generates the exact test path it tells users to run',
    () async {
      final doc = guide('starters/feature-kit');
      final term = RegExp(r'feature-kit ../notes "([^"]+)" --apply')
          .firstMatch(doc)!
          .group(1)!;
      final path = RegExp(r'flutter test (test/\S+\.dart)')
          .firstMatch(doc)!
          .group(1)!;
      final dir = await Directory.systemTemp.createTemp('feature-guide-');
      addTearDown(() => dir.delete(recursive: true));
      final manifest = File('${dir.path}/pubspec.yaml');
      const original = 'name: notes\n';
      await manifest.writeAsString(original);
      final preview = await generateFeature(
        dir,
        term,
        apply: false,
        profile: 'feature',
      );
      expect(preview['pending'], contains(path));
      expect(preview['written'], isEmpty);
      final result = await generateFeature(
        dir,
        term,
        apply: true,
        profile: 'feature',
      );
      expect(result['written'], contains(path));
      expect(File('${dir.path}/$path').existsSync(), isTrue);
      expect(await manifest.readAsString(), original);
      final repeat = await generateFeature(
        dir,
        term,
        apply: false,
        profile: 'feature',
      );
      for (final key in ['pending', 'written', 'conflicts']) {
        expect(repeat[key], isEmpty, reason: key);
      }
    },
  );

  test('sample evidence keeps a missing platform open and cannot approve', () {
    final source = guide('delivery/release-review')
        .split('```json\n')[1]
        .split('\n```')
        .first;
    final data = jsonDecode(source) as Map<String, dynamic>;
    final result = auditCandidate(
      data,
      data['commit'],
      DateTime.utc(2026, 12, 24),
    );
    final platforms = result['platforms'] as List;
    expect(
      platforms.singleWhere((row) => row['platform'] == 'windows')['blockers'],
      contains('platform-missing'),
    );
    expect(
      platforms.singleWhere((row) => row['platform'] == 'web')['blockers'],
      containsAll(['test', 'rollback', 'risk-1-unresolved']),
    );
    expect(result['decision'], 'rework');
    expect(result['evidenceComplete'], isFalse);
    expect(result['release'], isNull);
  });
}
