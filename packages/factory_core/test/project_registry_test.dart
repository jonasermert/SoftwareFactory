import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

String profile(String key, String repo, {String directory = 'app'}) => '''
$key:
  repository: $repo
  type: flutter-app
  name: example
  scope: Preserve API
  directory: $directory
  required: [lib/main.dart]
''';

void main() {
  test('preserves nested profile values as ordinary Dart collections', () {
    final result = parseProjectRegistry(profile('demo', 'sample_apps/Demo'));
    expect(result['demo']!['required'], ['lib/main.dart']);
    expect(result['demo']!['directory'], 'app');
  });
  test('rejects duplicate destinations ignoring case', () {
    expect(
      () => parseProjectRegistry(
        profile('one', 'sample_apps/Demo') + profile('two', 'sample_apps/demo'),
      ),
      throwsFormatException,
    );
  });
  test('accepts any owner and rejects traversal', () {
    expect(
      () => parseProjectRegistry(
        profile('demo', 'sample_apps/Demo', directory: '../app'),
      ),
      throwsFormatException,
    );
    expect(
      parseProjectRegistry(profile('demo', 'other/Demo')),
      contains('demo'),
    );
    for (final repo in ['other/../Demo', 'other', '../Demo', 'a b/Demo']) {
      expect(
        () => parseProjectRegistry(profile('demo', repo)),
        throwsFormatException,
        reason: repo,
      );
    }
  });
  test('rejects malformed catalog', () {
    expect(() => parseProjectRegistry('[]'), throwsFormatException);
  });
}
