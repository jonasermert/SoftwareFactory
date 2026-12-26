import 'dart:async';
import 'dart:io';

import 'package:factory_core/src/process_cleanup.dart';
import 'package:test/test.dart';

void main() {
  test(
    'missing taskkill helper still reaps the child and preserves timeout',
    () async {
      final folder = await Directory.systemTemp.createTemp('missing-helper-');
      addTearDown(() => folder.delete(recursive: true));
      await File('${folder.path}/child.dart').writeAsString(
        "import 'dart:io';\n"
        "Future<void> main() async { stdout.writeln('ready'); await stdin.drain<void>(); }",
      );
      final child = await Process.start(Platform.resolvedExecutable, [
        'child.dart',
      ], workingDirectory: folder.path);
      addTearDown(() async {
        child.kill();
        await child.exitCode;
      });
      await child.stdout.first.timeout(const Duration(seconds: 10));
      final deadline = TimeoutException('test deadline');
      var attempts = 0;
      Future<void> expire() async {
        try {
          throw deadline;
        } catch (_) {
          await terminateAndReap(child, () async {
            attempts++;
            throw const ProcessException('taskkill.exe', [], 'not found');
          });
          rethrow;
        }
      }

      await expectLater(
        expire().timeout(const Duration(seconds: 5)),
        throwsA(same(deadline)),
      );
      expect(attempts, 1);
      expect(await child.exitCode, isNot(0));
    },
  );
}
