import 'dart:io';

import 'package:factory_browser/compatibility.dart';
import 'package:test/test.dart';

void main() {
  const stats = {'expected': 30, 'unexpected': 0, 'skipped': 0, 'flaky': 0};
  test('only an executed and stable Playwright run passes', () {
    expect(browserResult(stats), (status: 'passed', reason: '30 Tests passed'));
    for (final key in ['unexpected', 'flaky']) {
      expect(browserResult({...stats, key: 1}).status, 'failed');
    }
    for (final patch in [
      {'expected': 0},
      {'skipped': 1},
    ]) {
      expect(browserResult({...stats, ...patch}).status, 'skipped');
    }
    for (final stats in [
      {},
      {'expected': 1, 'unexpected': 0, 'skipped': 0, 'flaky': -1},
      {'expected': false, 'unexpected': 0, 'skipped': 0, 'flaky': 0},
    ]) {
      expect(() => browserResult(stats), throwsFormatException);
    }
  });
  test(
    'reject browser arguments before opening a listener or spawning tools',
    () async {
      for (final value in ['chrome', 'all', '--help', 'chromium --ui']) {
        await expectLater(
          runContracts(Directory.systemTemp, value),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'missing browser dependencies and build cannot be reported as a pass',
    () async {
      final empty = await Directory.systemTemp.createTemp('browser-empty-');
      addTearDown(() => empty.delete(recursive: true));
      expect((await runContracts(empty, 'chromium')).status, 'missing');
      await expectLater(
        withCompatibilityBoard(empty, (_) async => fail('unexpected server')),
        throwsStateError,
      );
    },
  );
}
