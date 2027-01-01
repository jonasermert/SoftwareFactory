import 'dart:io';

import 'package:test/test.dart';

import '../../pi/pi_bundle.dart' show toolsRecipe;

void main() {
  test('Flutter tools are installed before switching to the service user', () {
    final recipe = toolsRecipe(
      File('infrastructure/Dockerfile.dart').readAsStringSync(),
    );
    expect(recipe.indexOf('apt-get install'), greaterThan(0));
    expect(
      recipe.indexOf('apt-get install'),
      lessThan(recipe.indexOf('USER 10001:10001')),
    );
    expect(recipe, contains(r'ENV PATH="/opt/runner/flutter/bin:${PATH}"'));
  });
  test(
    'Pi bootstrap and recovery in a private working directory',
    () async {
      // Directory.current is process-wide. Other suites must keep their own cwd.
      final cases = await Process.run(Platform.resolvedExecutable, [
        '--packages=.dart_tool/package_config.json',
        'tools/test/containers/pi_control_cases.dart',
      ]);
      expect(cases.exitCode, 0, reason: '${cases.stdout}\n${cases.stderr}');
      expect(cases.stdout, contains('All tests passed'));
    },
    skip: Platform.isWindows,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
