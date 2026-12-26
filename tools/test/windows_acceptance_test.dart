import 'dart:io';

import 'package:factory_core/platform_evidence.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../dart_distribution.dart' show stageDesktopEngine, windows;
import '../windows_acceptance.dart' as acceptance;

void main() {
  test(
    'desktop staging refuses to combine an earlier engine and a new build',
    () async {
      final stage = Directory.systemTemp.createTempSync('desktop-staging-');
      addTearDown(() => stage.delete(recursive: true));
      final marker = File(p.join(stage.path, 'engine', 'previous'))
        ..createSync(recursive: true);
      await expectLater(
        stageDesktopEngine(Directory('missing'), stage, 'a' * 40),
        throwsStateError,
      );
      expect(marker.existsSync(), isTrue);
    },
  );

  final source = Platform.environment['FACTORY_DESKTOP_PROBE_BUILD'];
  test(
    'staged Dart engine exercises the desktop protocol without writing a platform report',
    () async {
      final build = Directory(source!);
      final commit = File(p.join(build.path, 'factory-commit.txt'))
          .readAsStringSync()
          .trim();
      expect(commit, matches(r'^[0-9a-f]{40}$'));
      final manifest = File('$windows/pubspec.yaml').readAsStringSync();
      final version = RegExp(
        r'^version: (\S+)',
        multiLine: true,
      ).firstMatch(manifest)![1]!.split('+').first;
      final stage = Directory.systemTemp.createTempSync('desktop-engine-');
      addTearDown(() => stage.delete(recursive: true));
      await stageDesktopEngine(
        Directory(p.join(build.path, 'bundle')),
        stage,
        commit,
      );
      final exe = File(
        p.join(
          stage.path,
          'engine',
          'bin',
          Platform.isWindows ? 'factory_server.exe' : 'factory_server',
        ),
      );
      final observed = <String>[];
      await acceptance.exerciseDesktop(
        exe,
        trial: true,
        commit: commit,
        version: version,
        measure: (step, body) async {
          await body();
          observed.add(step);
        },
      );
      expect(observed, platformSteps['windows-amd64']!.skip(1).toList());
    },
    skip: source == null
        ? 'Requires a trusted local server build with a revision stamp'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test('Dart is the default and compatibility needs an explicit opt-in', () {
    for (final mode in ['hardware', 'vm', 'emulated']) {
      expect(acceptance.parseObserver(['--mode', mode]), (
        trial: true,
        mode: mode,
      ));
      expect(acceptance.parseObserver(['--reference', '--mode', mode]), (
        trial: false,
        mode: mode,
      ));
    }
    for (final bad in [
      ['--reference'],
      ['--mode', 'hosted'],
      ['--mode', 'vm', '--reference'],
      ['--legacy', '--mode', 'hardware'],
    ]) {
      expect(() => acceptance.parseObserver(bad), throwsFormatException);
    }
  });
  test('unknown modes never run the installer', () async {
    var called = false;
    await expectLater(
      acceptance.measureInstall(
        File('missing'),
        () async {
          called = true;
        },
        trial: true,
        mode: 'hosted',
      ),
      throwsStateError,
    );
    expect(called, isFalse);
  });
  test('no interactive installation without explicit mode', () async {
    await expectLater(acceptance.main(const []), throwsFormatException);
  });
  if (!Platform.isWindows) {
    test(
      'Linux and macOS cannot claim Windows hardware, VM or emulation',
      () async {
        for (final mode in ['hardware', 'vm', 'emulated']) {
          await expectLater(
            acceptance.measureInstall(
              File('missing'),
              () async => fail('install'),
              trial: true,
              mode: mode,
            ),
            throwsStateError,
          );
        }
      },
    );
  }
}
