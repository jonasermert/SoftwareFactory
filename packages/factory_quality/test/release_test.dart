import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_quality/factory_quality.dart';
import 'package:test/test.dart';

void main() {
  final catalog = parseProjectRegistry(
    File('../../config/projects.yaml').readAsStringSync(),
  );
  final fixture = jsonDecode(
    File('../../docs/contracts/release.json').readAsStringSync(),
  );
  const key = 'demobutton';
  final profile = catalog[key]!;
  final report = fixture['report'] as Json;
  final identity = <String, dynamic>{
    'head': report['head'],
    'type': profile['type'],
    'repository': report['repository'],
  };

  test('conventional version increments and incompatible changes', () {
    for (final e in {
      'fix: x': '1.2.4',
      'feat(ui): x': '1.3.0',
      'fix!: x': '2.0.0',
      'feat: x\n\nBREAKING CHANGE: x': '2.0.0',
    }.entries) {
      expect(bumpVersion('1.2.3', [e.key]), e.value);
    }
    expect(bumpVersion('0.3.4+7', ['feat: x']), '0.4.0+8');
    for (final value in ['1.0.0-pre', '1.2.03', '0.1.1+02']) {
      expect(() => bumpVersion(value, ['fix: x']), throwsFormatException);
    }
  });
  test('bind evidence to project, commit, mandatory ordered plan and exact counters', () {
    requireReleaseEvidence(report, key, identity, profile);
    final steps = report['steps'] as List;
    for (final patch in [
      {'project': 'other'},
      {'head': 'old'},
      {'repository': 'example'},
      {'status': 'planned'},
      {'steps': []},
      {'steps': steps.reversed.toList()},
      {'steps': steps.skip(1).toList()},
      for (final change in [
        {'exit_code': false},
        {'exit_code': 1},
        {'argv': null},
        {'status': 'skipped'},
        {'cwd': 'other'},
      ])
        {
          'steps': [
            {...steps.first as Json, ...change},
            ...steps.skip(1),
          ],
        },
      for (final (covered, total, minimum) in [
        (79, 100, 80),
        (90, 100, 50),
        (0, 0, 80),
        (101, 100, 80),
        (90, 100, 80.0),
      ])
        {
          'minimum': 80,
          'coverage': {
            'passed': true,
            'covered': covered,
            'total': total,
            'minimum': minimum,
          },
        },
    ]) {
      expect(
        () => requireReleaseEvidence(
          {...report, ...patch},
          key,
          identity,
          profile,
        ),
        throwsFormatException,
        reason: patch.toString(),
      );
    }
  });
  test(
    'native self-check binds ordered argv, working directories and the engine',
    () {
      const factory = 'softwarefactory';
      final entry = catalog[factory]!;
      final steps = profilePlan(entry, dartFactory: true)
          .map((cmd) => {...cmd.toJson(), 'status': 'passed', 'exit_code': 0})
          .toList();
      final data = <String, dynamic>{
        'project': factory,
        'repository': entry['repository'],
        'head': 'abc',
        'status': 'passed',
        'factoryEngine': 'dart',
        'steps': steps,
      };
      void check(Json patch) => requireDartSelfCheck(
        {...data, ...patch},
        factory,
        {...entry, 'head': 'abc'},
        entry,
      );
      check({});
      final offline = profilePlan(entry, dartFactory: true, offline: true)
          .map((cmd) => {...cmd.toJson(), 'status': 'passed', 'exit_code': 0})
          .toList();
      check({'offline': true, 'steps': offline});
      expect(() => check({'steps': offline}), throwsFormatException);
      expect(() => check({'offline': true}), throwsFormatException);
      expect(
        () => profilePlan(entry, dartFactory: false, offline: true),
        throwsFormatException,
      );
      expect(
        profilePlan(entry, offline: true).first.argv,
        contains('--offline'),
      );
      for (final patch in [
        {'factoryEngine': 'other'},
        {'steps': steps.reversed.toList()},
        {'steps': steps.skip(1).toList()},
        {
          'steps': [...steps, steps.first],
        },
        for (final change in [
          {
            'argv': ['other', ...(steps.first['argv'] as List).skip(1)],
          },
          {'cwd': '..'},
          {'exit_code': 1},
          {'status': 'skipped'},
        ])
          {
            'steps': [
              {...steps.first, ...change},
              ...steps.skip(1),
            ],
          },
      ]) {
        expect(() => check(patch), throwsFormatException);
      }
      data.remove('factoryEngine');
      expect(() => check({}), throwsFormatException);
    },
  );
  test('factory regression checks accept alternate virtualenv paths only for Python', () {
    const factory = 'softwarefactory';
    final entry = catalog[factory]!;
    final steps =
        profilePlan(entry, dartFactory: false, python: '/env/bin/python3.12')
            .map((cmd) => {...cmd.toJson(), 'status': 'passed', 'exit_code': 0})
            .toList();
    final data = {
      'project': factory,
      'repository': entry['repository'],
      'head': 'abc',
      'status': 'passed',
      'steps': steps,
    };
    void check() =>
        requireReleaseEvidence(data, factory, {...entry, 'head': 'abc'}, entry);
    check();
    steps.first['argv'] = ['other', ...(steps.first['argv'] as List).skip(1)];
    expect(check, throwsFormatException);
  });
  test(
    'replay legacy draft with applicable patch and protect the checkout',
    () async {
      final temp = Directory.systemTemp.createTempSync('release-');
      addTearDown(() => temp.delete(recursive: true));
      final dir = Directory('${temp.path}/project')..createSync();
      Future<String> git(List<String> args) => checkoutGit(dir, [
        '-c',
        'user.name=Testing',
        '-c',
        'user.email=test@example.invalid',
        ...args,
      ]);
      await git(['init', '-q']);
      await git(['config', 'core.autocrlf', 'false']);
      await git([
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/demobutton.git',
      ]);
      for (final name in [
        'lib/demo_button.dart',
        'example/pubspec.yaml',
        'example/lib/main.dart',
      ]) {
        File('${dir.path}/$name').createSync(recursive: true);
      }
      File('${dir.path}/pubspec.yaml').writeAsStringSync(fixture['manifest']);
      await git(['add', '.']);
      await git(['commit', '-qm', 'base']);
      final base = await git(['rev-parse', 'HEAD']);
      File('${dir.path}/lib/demo_button.dart').writeAsStringSync('// change');
      await git(['commit', '-qam', 'feat: Outline']);
      final head = await git(['rev-parse', 'HEAD']);
      final data = {...report, 'head': head};
      final draft = await prepareRelease(
        key,
        profile,
        dir,
        'HEAD~1',
        null,
        data,
      );
      final expected = jsonDecode(
        jsonEncode(fixture['expected'])
            .replaceAll(report['head'], head)
            .replaceAll(fixture['expected']['base'], base),
      );
      expect(draft, expected);
      final output = Directory('${temp.path}/draft');
      exportRelease(draft, dir, output);
      expect(
        jsonDecode(File('${output.path}/release.json').readAsStringSync()),
        draft,
      );
      await git(['apply', '--check', '${output.path}/pubspec.patch']);
      expect(() => exportRelease(draft, dir, output), throwsFormatException);
      expect(
        () => exportRelease(draft, dir, Directory('${dir.path}/draft')),
        throwsFormatException,
      );
      expect(await git(['status', '--porcelain']), '');
      await expectLater(
        prepareRelease(key, profile, dir, 'HEAD', null, data),
        throwsFormatException,
      );
      await expectLater(
        prepareRelease(key, profile, dir, 'HEAD~1', '0.3.0', data),
        throwsFormatException,
      );
      File('${dir.path}/untracked').createSync();
      await expectLater(
        prepareRelease(key, profile, dir, 'HEAD~1', null, data),
        throwsFormatException,
      );
    },
  );
}
