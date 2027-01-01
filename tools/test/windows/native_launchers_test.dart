import 'package:test/test.dart';

import '../../start.dart' show acceptEngineFlag;
import '../../windows/windows_launcher.dart' show windowsCommand;

void main() {
  test('the launcher forwards options and refuses the removed engine', () {
    for (final flag in [null, '--dart-engine']) {
      final args = [
        '--no-browser',
        if (flag != null) flag,
        '--state',
        'folder with spaces',
      ];
      acceptEngineFlag(args);
      expect(args, ['--no-browser', '--state', 'folder with spaces']);
    }
    for (final args in [
      ['--reference'],
      ['--dart-engine', '--reference'],
      ['--dart-engine', '--dart-engine'],
    ]) {
      expect(() => acceptEngineFlag(args), throwsFormatException);
    }
  });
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
  test('Windows builds refuse the removed engine and unknown options', () {
    expect(windowsCommand(['publish']), ['tools/windows/windows_distribution.dart']);
    for (final args in [
      ['package', '-Reference'],
      ['build', '--reference'],
      ['publish', '--portable'],
      ['package', '-TestWindow'],
      ['build', '--publish'],
    ]) {
      expect(() => windowsCommand(args), throwsFormatException);
    }
  });
}
