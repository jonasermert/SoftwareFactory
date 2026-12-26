import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'fixtures/offline_flutter.dart' show offlineArgs;

void main() {
  test('offline comparison keeps analysis and coverage flags and rejects unexpected commands', () {
    expect(offlineArgs(['--version']), ['--version']);
    expect(offlineArgs(['pub', 'get']), ['pub', 'get', '--offline']);
    for (final args in [
      ['test', '--coverage'],
      ['analyze', '--fatal-infos'],
    ]) {
      expect(offlineArgs(args), [...args, '--no-pub']);
    }
    for (final args in [
      <String>[],
      ['pub', 'upgrade'],
      ['test'],
      ['analyze'],
    ]) {
      expect(() => offlineArgs(args), throwsFormatException);
    }
  });
  test(
    'compare the live reference and Dart on one disposable Git revision',
    () async {
      final temp = Directory.systemTemp.createTempSync('factory-compare-');
      addTearDown(() => temp.delete(recursive: true));
      final tools = <String, String>{};
      final offline = Platform.environment['FACTORY_COMPARE_OFFLINE_FLUTTER'];
      if (offline != null) {
        final sdk = File(offline);
        if (!Platform.isLinux || !sdk.isAbsolute || !sdk.existsSync()) {
          throw StateError(
            'Expected an absolute local Flutter executable on Linux',
          );
        }
        final bin = Directory('${temp.path}/bin')..createSync();
        final compiled = await Process.run(Platform.resolvedExecutable, [
          'compile',
          'exe',
          '-DFLUTTER_BINARY=${sdk.resolveSymbolicLinksSync()}',
          'test/fixtures/offline_flutter.dart',
          '-o',
          '${bin.path}/flutter',
        ]);
        expect(compiled.exitCode, 0, reason: '${compiled.stderr}');
        tools['PATH'] = '${bin.path}:${Platform.environment['PATH']}';
      }
      final repo = Directory('${temp.path}/trusted checkout')..createSync();
      void write(String path, String content) {
        File('${repo.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(content);
      }

      write('.gitignore', '.dart_tool/\nbuild/\ncoverage/\n');
      write('pubspec.yaml', '''name: comparison_fixture
environment:
  sdk: ^3.13.0
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  flutter_test:
    sdk: flutter
''');
      write('lib/sample.dart', '''int absolute(int n) {
  if (n < 0) {
    return -n;
  }
  return n;
}
''');
      write(
        'test/sample_test.dart',
        '''import 'package:comparison_fixture/sample.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('positive', () => expect(absolute(7), 7));
}
''',
      );
      for (final cmd in [
        ['flutter', 'pub', 'get', '--offline'],
        ['dart', 'format', '.'],
        ['git', 'init', '-b', 'main'],
        ['git', 'add', '.'],
        [
          'git',
          '-c',
          'user.name=Fixture',
          '-c',
          'user.email=test@example.invalid',
          'commit',
          '-m',
          'fixture',
        ],
      ]) {
        final result = await Process.run(
          cmd.first,
          cmd.skip(1).toList(),
          workingDirectory: repo.path,
        );
        expect(result.exitCode, 0, reason: '${result.stderr}${result.stdout}');
      }

      Future<Map> report(
        bool reference,
        int threshold,
        int code,
        String status,
      ) async {
        final command = reference
            ? [
                Platform.environment['FACTORY_PYTHON'] ?? 'python3',
                '-m',
                'scripts.quality',
                repo.path,
                '--run',
              ]
            : [
                Platform.resolvedExecutable,
                'packages/factory_cli/bin/factory.dart',
                'run',
                '--local',
                repo.path,
              ];
        final result = await Process.run(
          command.first,
          [...command.skip(1), '--min-coverage', '$threshold'],
          workingDirectory: '../..',
          environment: {...tools, 'FACTORY_STATE': '${temp.path}/state'},
        );
        expect(
          result.exitCode,
          code,
          reason: '${result.stdout}\n${result.stderr}',
        );
        final data = jsonDecode(result.stdout) as Map;
        expect(
          data['status'],
          status,
          reason: '${result.stdout}\n${result.stderr}',
        );
        for (final step in data['steps'] ?? []) {
          expect(step.remove('seconds'), isNonNegative);
        }
        return data;
      }

      Future<void> compare(int minimum, int code, String status) async {
        final before = await report(true, minimum, code, status);
        final after = await report(false, minimum, code, status);
        expect(after, before);
        if (status == 'failed') expect(after['diagnosis'], 'coverage');
      }

      await compare(0, 0, 'passed');
      await compare(100, 1, 'failed');
      write('untracked', 'dirty');
      await compare(0, 1, 'blocked');
    },
    skip: Platform.environment['FACTORY_COMPARE_QUALITY'] != '1',
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
