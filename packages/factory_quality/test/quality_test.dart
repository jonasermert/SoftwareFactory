import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_quality/factory_quality.dart';
import 'package:test/test.dart';

const valid = 'SF:x\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\n';

void main() {
  test('coverage thresholds use exact counts before display rounding', () {
    expect(coverageSummary(valid, 50)['passed'], isTrue);
    expect(coverageSummary(valid, 51)['passed'], isFalse);
    final result = coverageSummary(
      '${valid}SF:x\nDA:2,1\nend_of_record\n',
      100,
    );
    expect(result['covered'], 2);
    expect(result['total'], 2);
  });
  test('reject malformed or contradictory records before merging', () {
    for (final source in [
      '',
      'DA:1,1',
      'SF:x\nDA:1,1',
      'end_of_record',
      valid.replaceFirst('LF:2', 'LF:1'),
      valid.replaceFirst('LH:1', 'LH:0\nLH:1'),
      valid.replaceFirst('DA:1,1', 'DA:0,-1'),
      valid.replaceFirst('LF:2', 'LF: 2'),
      valid.replaceFirst('DA:2,0', 'DA:2,0,1,2'),
    ]) {
      expect(
        () => coverageSummary(source, 0),
        throwsFormatException,
        reason: source,
      );
    }
    expect(() => coverageSummary(valid, 101), throwsFormatException);
  });
  test('fixed plan includes nested example, focus and final dry run', () {
    const profile = {
      'type': 'flutter-package',
      'directory': 'pkg',
      'test_example': true,
      'focused_tests': ['test/a_test.dart'],
    };
    final plan = profilePlan(profile, preview: true);
    expect(plan[2].cwd, 'pkg/example');
    expect(plan[6].argv, ['flutter', 'test', 'test/a_test.dart']);
    expect(plan.last.argv, ['flutter', 'pub', 'publish', '--dry-run']);
    expect(
      () => profilePlan({
        ...profile,
        'focused_tests': ['test/../a_test.dart'],
      }),
      throwsFormatException,
    );
    expect(() => profilePlan({'type': 'shell'}), throwsFormatException);
    expect(profilePlan({'type': 'dart-app'}).last.argv, ['dart', 'test']);
  });

  late Directory root;
  final policy = FactoryPolicy.parse(
    File('../../config/settings.yaml').readAsStringSync(),
  );
  File write(String path, String content) {
    final file = File('${root.path}/$path');
    file.parent.createSync(recursive: true);
    return file..writeAsStringSync(content);
  }

  void git(List<String> args) {
    final result = Process.runSync('git', [
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.invalid',
      ...args,
    ], workingDirectory: root.path);
    expect(result.exitCode, 0, reason: result.stderr.toString());
  }

  group('real Git checkout with controlled SDK process', () {
    setUp(() {
      root = Directory(
        Directory.systemTemp
            .createTempSync('quality space ')
            .resolveSymbolicLinksSync(),
      );
      write(
        'pubspec.yaml',
        'name: demo\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );
      write('lib/sample.dart', 'void main() {}\n');
      write('.gitignore', 'build/\n');
      git(['init', '-q']);
      git(['add', '.']);
      git(['commit', '-qm', 'initial']);
    });
    tearDown(() => root.deleteSync(recursive: true));
    test('an unregistered project cannot select a relative checkout', () async {
      final catalog = parseProjectRegistry(
        File('../../config/projects.yaml').readAsStringSync(),
      );
      final quality = QualityEngine(
        catalog,
        policy,
        (a, b, c, d) async => fail('Unexpected tool execution'),
      );
      await expectLater(
        quality.check(root, project: '../other', run: true),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Project is not registered',
          ),
        ),
      );
    });
    QualityEngine engine([void Function(Command)? hook]) => QualityEngine(
      {},
      policy,
      (cmd, dir, time, signal) async {
        if (cmd.argv.contains('--coverage')) write('coverage/lcov.info', valid);
        hook?.call(cmd);
        return 0;
      },
    );
    test('preview never starts the executor or needs a clean tree', () async {
      write('new', '');
      final service = engine((_) => fail('preview executed a command'));
      expect((await service.check(root))['status'], 'planned');
      await expectLater(service.check(root, run: true), throwsFormatException);
      await expectLater(
        service.check(root, member: '../'),
        throwsFormatException,
      );
      await expectLater(
        service.check(root, repair: true),
        throwsFormatException,
      );
    });
    test('deduplicate suites, require specific integration device', () {
      write('test/golden/a_test.dart', '');
      write('integration_test/x_test.dart', '');
      expect(selectTests(root, ['golden', 'golden'], null), [
        ['flutter', 'test', 'test/golden/a_test.dart'],
      ]);
      for (final id in [null, '', 'all', '-d']) {
        expect(
          () => selectTests(root, ['integration'], id),
          throwsFormatException,
        );
      }
      expect(selectTests(root, ['integration'], 'device').single, [
        'flutter',
        'test',
        '-d',
        'device',
        'integration_test/x_test.dart',
      ]);
      expect(
        () => selectTests(root, ['accessibility'], null),
        throwsFormatException,
      );
    });
    test('fresh report and ignored build artifacts allowed', () async {
      final report = await engine((_) => write('build/log', ''))
          .check(root, run: true, minimum: 50);
      expect(report['status'], 'passed', reason: '$report');
    });
    test('missing fresh measurements block successful SDK exit', () async {
      final report = await QualityEngine(
        {},
        policy,
        (a, b, c, d) async => 0,
      ).check(root, run: true);
      expect(report['status'], 'blocked');
    });
    test('fail on coverage below minimum even on exit zero', () async {
      final report = await engine().check(root, run: true, minimum: 51);
      expect(report['diagnosis'], 'coverage');
      expect(report['steps'].last['exit_code'], 0);
    });
    for (final change in ['index', 'head', 'source', 'untracked']) {
      test('block changes to $change even after successful tests', () async {
        final report = await engine((cmd) {
          if (!cmd.argv.contains('--coverage')) return;
          switch (change) {
            case 'index':
              write('lib/sample.dart', 'changed');
              git(['add', 'lib/sample.dart']);
              write('lib/sample.dart', 'void main() {}\n');
            case 'head':
              git(['commit', '--allow-empty', '-qm', 'other']);
            case 'source':
              write('lib/sample.dart', 'changed');
            case 'untracked':
              write('lib/new.dart', '');
          }
        }).check(root, run: true);
        expect(report['status'], 'blocked', reason: '$report');
      });
    }
    test(
      'changing coverage during example test invalidates evidence',
      () async {
        write('example/pubspec.yaml', 'name: demo_example\n');
        write('example/test/x_test.dart', '');
        git(['add', 'example']);
        git(['commit', '-qm', 'example']);
        final report = await engine((cmd) {
          if (cmd.cwd == 'example' && cmd.argv.last == 'test')
            write('coverage/lcov.info', 'changed');
        }).check(root, run: true);
        expect(report['status'], 'blocked');
        expect(report.containsKey('coverage'), isFalse);
      },
    );
    for (final status in ['failed', 'timeout', 'cancelled', 'blocked']) {
      test('$status stops subsequent steps', () async {
        final report = await QualityEngine({}, policy, (a, b, c, d) async {
          if (status == 'timeout') throw TimeoutException('');
          if (status == 'cancelled') throw const Cancelled();
          if (status == 'blocked') throw const ProcessException('dart', []);
          return 7;
        }).check(root, run: true);
        expect(report['status'], status);
        expect(report['steps'].last['status'], 'skipped');
      });
    }
    test('classify SDK failures and prefer timeout over format diagnosis', () {
      for (final entry in {
        'analyze': 'analysis',
        'test': 'test',
        'build': 'build',
        'pub': 'dependencies',
        'other': 'unknown',
      }.entries) {
        expect(diagnose(['flutter', entry.key], 'failed').$1, entry.value);
      }
      expect(diagnose(formatCheck, 'timeout').$1, 'timeout');
    });

    test(
      'verify the first successful format repair and preserve its diff',
      () async {
        var checks = 0;
        final report = await QualityEngine({}, policy, (
          cmd,
          dir,
          time,
          signal,
        ) async {
          if (cmd.argv.contains('--output=none')) return checks++ == 0 ? 1 : 0;
          if (cmd.argv.contains('format')) {
            expect(cmd.argv, ['dart', 'format', 'lib/sample.dart']);
            write('lib/sample.dart', 'void main() {\n}\n');
          }
          if (cmd.argv.contains('--coverage'))
            write('coverage/lcov.info', valid);
          return 0;
        }).check(root, run: true, repair: true);
        expect(checks, 2);
        expect(report['repairs'].single['verify_exit'], 0);
        expect(report['status'], 'repaired');
      },
    );

    test(
      'stop at the repair budget even when each attempt changes the diff',
      () async {
        var attempts = 0;
        final report = await QualityEngine({}, policy, (
          cmd,
          dir,
          time,
          signal,
        ) async {
          if (cmd.argv.contains('--output=none')) return 1;
          if (cmd.argv.contains('format'))
            write('lib/sample.dart', '// attempt ${++attempts}\n');
          return 0;
        }).check(root, run: true, repair: true);
        expect(report['status'], 'failed');
        expect(attempts, policy.maxRepairAttempts);
        expect(report['repairs'], hasLength(attempts));
      },
    );

    test(
      'a formatter tool failure is preserved without retry or verification',
      () async {
        var attempts = 0;
        final report = await QualityEngine({}, policy, (
          cmd,
          dir,
          time,
          signal,
        ) async {
          if (cmd.argv.contains('--output=none')) return 1;
          if (!cmd.argv.contains('format')) return 0;
          attempts++;
          return 65;
        }).check(root, run: true, repair: true);
        expect(attempts, 1);
        expect(report['repairs'].single['format_exit'], 65);
        expect(report['repairs'].single, isNot(contains('verify_exit')));
        expect(
          report['steps'].firstWhere(
            (s) => s['status'] == 'failed',
          )['exit_code'],
          65,
        );
      },
    );

    final projects = parseProjectRegistry(
      File('../../config/projects.yaml').readAsStringSync(),
    );
    void pilotCheckout(String key) {
      final profile = projects[key]!;
      for (final file in (profile['required'] as List).cast<String>()) {
        write(file, '');
      }
      write(
        'pubspec.yaml',
        'name: ${profile["name"]}\ndependencies:\n  flutter: {sdk: flutter}\n',
      );
      git([
        'remote',
        'add',
        'origin',
        'https://github.com/${profile["repository"]}.git',
      ]);
      git(['add', '.']);
      git(['commit', '-qm', 'pilot']);
    }

    test(
      'widget pilot runs example dependencies and tests without publishing',
      () async {
        const key = 'demobutton';
        pilotCheckout(key);
        final commands = <Command>[];
        final engine = QualityEngine(projects, policy, (
          cmd,
          dir,
          time,
          signal,
        ) async {
          commands.add(cmd);
          if (cmd.argv.contains('--coverage'))
            write('coverage/lcov.info', valid);
          return 0;
        });
        expect(
          (await engine.check(root, project: key, run: true))['status'],
          'passed',
        );
        expect(commands.last.cwd, 'example');
        expect(commands.last.argv, ['flutter', 'test']);
        expect(
          commands.where((c) => c.cwd == 'example').map((c) => c.argv),
          contains(equals(['flutter', 'pub', 'get'])),
        );
        expect(commands.any((c) => c.argv.contains('publish')), isFalse);
        expect(profilePlan(projects[key]!, preview: true).last.argv, [
          'flutter',
          'pub',
          'publish',
          '--dry-run',
        ]);
        File('${root.path}/example/pubspec.yaml').deleteSync();
        await expectLater(
          engine.check(root, project: key),
          throwsFormatException,
        );
      },
    );

    test(
      'expenses pilot plans three focused tests before full coverage',
      () async {
        const key = 'demoexpenses';
        pilotCheckout(key);
        final engine = QualityEngine(
          projects,
          policy,
          (a, b, c, d) async => fail('preview executed a command'),
        );
        final report = await engine.check(root, project: key);
        expect(report['type'], 'flutter-app');
        expect(report['tests'], 3);
        expect(report['status'], 'planned');
        final steps = report['steps'] as List;
        expect(
          steps[steps.length - 2]['argv'],
          contains('test/expensee_test.dart'),
        );
        expect(steps.last['argv'], ['flutter', 'test', '--coverage']);
        expect(
          () => profilePlan(projects[key]!, preview: true),
          throwsFormatException,
        );
        await expectLater(
          engine.check(root, project: 'demobutton'),
          throwsFormatException,
        );
      },
    );

    test(
      'a failed expenses focus test skips the full coverage suite',
      () async {
        const key = 'demoexpenses';
        pilotCheckout(key);
        final report = await QualityEngine(projects, policy, (
          cmd,
          dir,
          time,
          signal,
        ) async {
          expect(cmd.argv, isNot(contains('--coverage')));
          return cmd.argv.contains('test/expensee_test.dart') ? 1 : 0;
        }).check(root, project: key, run: true);
        expect(report['status'], 'failed');
        expect(report['steps'].last['status'], 'skipped');
      },
    );

    test('format repair is bounded and generated files are excluded', () async {
      write('lib/a.g.dart', '');
      write('lib/b.dart', '// GENERATED CODE');
      git(['add', 'lib']);
      git(['commit', '-qm', 'generated']);
      final report = await QualityEngine({}, policy, (
        cmd,
        dir,
        time,
        signal,
      ) async {
        if (cmd.argv.contains('--output=none')) return 1;
        if (cmd.argv.contains('format'))
          expect(cmd.argv, ['dart', 'format', 'lib/sample.dart']);
        return 0;
      }).check(root, run: true, repair: true);
      expect(report['status'], 'failed');
      expect(report['repairs'], hasLength(1));
    });
    test('reject source symlinks and hardlinks before repair', () async {
      await Link('${root.path}/lib/link.dart').create('sample.dart');
      git(['add', 'lib']);
      await expectLater(trackedSources(root), throwsFormatException);
      git(['rm', '-f', 'lib/link.dart']);
      expect(
        Process.runSync('ln', [
          'lib/sample.dart',
          'lib/hard.dart',
        ], workingDirectory: root.path).exitCode,
        0,
      );
      await expectLater(trackedSources(root), throwsFormatException);
    }, skip: Platform.isWindows ? 'Unix links' : false);
  });
  test('live cancellation terminates the child while streaming', () async {
    final tmp = Directory.systemTemp.createTempSync();
    addTearDown(() => tmp.deleteSync(recursive: true));
    File('${tmp.path}/sleep.dart').writeAsStringSync(
      "void main() async { print('ready'); await Future.delayed(Duration(seconds: 20)); }",
    );
    final token = Cancellation();
    final runner = LocalProcesses((s, {required isError}) {
      if (s.contains('ready')) token.cancel();
    });
    final cmd = Command('.', [Platform.resolvedExecutable, 'sleep.dart']);
    await expectLater(
      runner.run(cmd, tmp, const Duration(seconds: 10), token),
      throwsA(isA<Cancelled>()),
    );
    await expectLater(
      runner.run(cmd, tmp, const Duration(milliseconds: 100), Cancellation()),
      throwsA(isA<TimeoutException>()),
    );
  });
  test('compare legacy CLI fixtures including exit codes', () async {
    final cases = jsonDecode(
      File('../../docs/contracts/quality.json').readAsStringSync(),
    ) as List;
    for (final item in cases) {
      final args = (item['args'] as List).cast<String>();
      final local = args.first.startsWith('examples/');
      final result = await Process.run(
        Platform.resolvedExecutable,
        [
          'packages/factory_cli/bin/factory.dart',
          'plan',
          if (local) '--local',
          ...args,
          if (args.first == 'softwarefactory') '--reference',
        ],
        workingDirectory: '../..',
        environment: {'FACTORY_PYTHON': '<python>'},
      );
      expect(result.exitCode, item['exit'], reason: '$args ${result.stderr}');
      final output = jsonDecode(result.stdout);
      if (!local && output['head'] != null) {
        expect(
          output['head'],
          (await checkoutGit(Directory.current, ['rev-parse', 'HEAD'])),
        );
        output['head'] = item['output']['head'];
        if (item['output']['type'] == 'warp-factory') {
          // The historical snapshot includes tests subsequently moved to
          // Dart. Check the current inventory, then compare the pinned output.
          final files = Directory('../../tests')
              .listSync(followLinks: false)
              .whereType<File>()
              .where(
                (file) =>
                    RegExp(r'^test_.*\.py$')
                        .hasMatch(file.uri.pathSegments.last),
              );
          expect(
            output['tests'],
            files.length,
            reason: 'Factory test inventory',
          );
          output['tests'] = item['output']['tests'];
        }
      }
      final expected = Map<String, dynamic>.from(item['output'] as Map);
      if (args.first == 'examples/adaptive_form' &&
          expected.containsKey('dependencies')) {
        // The frozen plan predates Material's extraction from the SDK.
        expect(expected['dependencies'], ['flutter']);
        expected['dependencies'] = ['flutter', 'material_ui'];
      }
      expect(output, expected, reason: '$args');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
