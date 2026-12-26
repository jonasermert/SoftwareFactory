import 'package:test/test.dart';

import '../start.dart' show selectNative;
import '../windows_launcher.dart' show windowsCommand;

void main() {
  test(
    'portable defaults to Dart and preserves state and forwarding options',
    () {
      for (final flag in [null, '--dart-engine', '--reference']) {
        final args = [
          '--no-browser',
          if (flag != null) flag,
          '--state',
          'folder with spaces',
        ];
        expect(selectNative(args), flag != '--reference');
        expect(args, ['--no-browser', '--state', 'folder with spaces']);
      }
      for (final second in ['--reference', '--dart-engine']) {
        expect(
          () => selectNative(['--reference', second]),
          throwsFormatException,
        );
      }
    },
  );
  test('Windows native builds keep installer and portable modes separate', () {
    const native = ['tools/dart_distribution.dart', 'windows'];
    expect(windowsCommand(['package']), native);
    expect(windowsCommand(['build']), [...native, '--portable']);
    expect(windowsCommand(['build', '-TestWindow']), [
      ...native,
      '--portable',
      '--test-window',
    ]);
  });
  test('Only explicit local Windows builds allow the reference engine', () {
    const tool = 'tools/windows_distribution.dart';
    expect(windowsCommand(['package', '-Reference']), [tool, 'package']);
    expect(windowsCommand(['build', '-Reference', '-TestWindow']), [
      tool,
      'build',
      '-testwindow',
    ]);
    expect(windowsCommand(['publish']), [tool, 'publish']);
    for (final args in [
      ['publish', '-Reference'],
      ['publish', '--portable'],
      ['package', '-TestWindow'],
      ['build', '-Reference', '--reference'],
      ['build', '--publish'],
    ]) {
      expect(() => windowsCommand(args), throwsFormatException);
    }
  });
}
