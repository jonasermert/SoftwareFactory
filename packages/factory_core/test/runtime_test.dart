import 'dart:async';
import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  const source = '''
version: 1
timeout_minutes: 180
max_review_rounds: 5
max_repair_attempts: 1
budget_usd: null
''';
  test('policy preserves strict numeric bounds and optional budget', () {
    expect(FactoryPolicy.parse(source).timeoutMinutes, 180);
    expect(
      FactoryPolicy.parse(source.replaceFirst('null', '0.5')).budgetUsd,
      .5,
    );
    for (final invalid in [
      '${source}extra: 1',
      source.replaceFirst('180', '181'),
      source.replaceFirst('180', 'true'),
      source.replaceFirst('null', '0'),
      source.replaceFirst('null', '.inf'),
      source.replaceFirst('null', '.nan'),
      source.replaceFirst('null', '-1'),
      source.replaceFirst('rounds: 5', 'rounds: 0'),
      source.replaceFirst('attempts: 1', 'attempts: 999'),
      source.replaceFirst('version: 1', 'version: 2'),
    ]) {
      expect(() => FactoryPolicy.parse(invalid), throwsFormatException);
    }
  });
  test(
    'streams stdout and stderr separately, preserves argv and exit',
    () async {
      final out = StringBuffer(), error = StringBuffer();
      final tmp = Directory.systemTemp.createTempSync('command space ');
      addTearDown(() => tmp.deleteSync(recursive: true));
      File('${tmp.path}/child.dart').writeAsStringSync("""
import 'dart:io';
void main(List<String> args) { stdout.write(args.single); stderr.write('err'); exitCode=17; }
""");
      final runner = LocalProcesses(
        (s, {required isError}) => (isError ? error : out).write(s),
      );
      const literal = 'one & two | three';
      expect(
        await runner.run(
          Command('.', [Platform.resolvedExecutable, 'child.dart', literal]),
          tmp,
          const Duration(seconds: 20),
          Cancellation(),
        ),
        17,
      );
      expect(out.toString(), literal);
      expect(error.toString(), 'err');
    },
  );
  test(
    'a live deadline reaps the direct child and releases its handle',
    () async {
      final tmp = Directory.systemTemp.createTempSync('deadline ');
      addTearDown(() => tmp.deleteSync(recursive: true));
      File('${tmp.path}/wait.dart').writeAsStringSync(
        'Future<void> main() => Future<void>.delayed(const Duration(minutes: 1));',
      );
      late Process child;
      var releases = 0;
      final runner = LocalProcesses(
        (_, {required isError}) {},
        attach: (process) {
          child = process;
          return () => releases++;
        },
      );
      await expectLater(
        runner.run(
          Command('.', [Platform.resolvedExecutable, 'wait.dart']),
          tmp,
          const Duration(seconds: 1),
          Cancellation(),
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(releases, 1);
      expect(
        await child.exitCode.timeout(const Duration(seconds: 2)),
        isNot(0),
      );
    },
  );

  test('cancel before launch and enforce deadline', () async {
    final runner = LocalProcesses((_, {required isError}) {});
    final command = Command('.', [Platform.resolvedExecutable, '--version']);
    await expectLater(
      runner.run(command, Directory.current, Duration.zero, Cancellation()),
      throwsA(isA<TimeoutException>()),
    );
    await expectLater(
      runner.run(
        command,
        Directory.current,
        const Duration(seconds: 1),
        Cancellation()..cancel(),
      ),
      throwsA(isA<Cancelled>()),
    );
  });
}
