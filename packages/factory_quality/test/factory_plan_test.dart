import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_quality/factory_quality.dart';
import 'package:test/test.dart';

void main() {
  final entry = parseProjectRegistry(
    File('../../config/projects.yaml').readAsStringSync(),
  )['softwarefactory']!;
  test('the library checks Factory checkouts with Dart only', () async {
    final root = await Directory.systemTemp.createTemp('factory default ');
    addTearDown(() => root.delete(recursive: true));
    Future<void> git(List<String> args) async {
      await checkoutGit(root, [
        '-c',
        'user.name=Testing',
        '-c',
        'user.email=test@example.invalid',
        ...args,
      ]);
    }

    void write(String path, [String text = '']) {
      File('${root.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
    }

    write('factory/factory.yaml', "name: ${entry['name']}\n");
    for (final member in factoryDartTestPackages) {
      write('$member/test/local_test.dart');
    }
    await git(['init', '-q']);
    await git([
      'remote',
      'add',
      'origin',
      "https://github.com/${entry['repository']}.git",
    ]);
    await git(['add', '.']);
    await git(['commit', '-qm', 'test']);
    final called = <String>[];
    final engine = QualityEngine(
      {'softwarefactory': entry},
      FactoryPolicy.parse(
        File('../../config/settings.yaml').readAsStringSync(),
      ),
      (command, directory, remaining, stop) async {
        called.add(command.argv.first);
        return 0;
      },
    );
    final plan = await engine.check(root, project: 'softwarefactory');
    expect(plan['factoryEngine'], 'dart');
    expect(plan['tests'], factoryDartTestPackages.length);
    expect(plan['steps'], [for (final c in profilePlan(entry)) c.toJson()]);
    expect(called, isEmpty);
    final checked = await engine.check(
      root,
      project: 'softwarefactory',
      run: true,
      offline: true,
    );
    expect(checked['status'], 'passed', reason: checked.toString());
    expect(checked['offline'], isTrue);
    expect(called, isNotEmpty);
    expect(called, everyElement(isIn(['dart', 'flutter'])));
  });

  test('self-check pins workspace, routing, knowledge, tooling, server and desktop without Python', () {
    final commands = profilePlan(entry);
    expect(commands.first.argv, [
      'flutter',
      'pub',
      'get',
      '--enforce-lockfile',
    ]);
    expect(commands[1].argv.last, 'sync');
    expect(commands[2].argv.sublist(3), ['knowledge', 'audit']);
    expect(commands[3].argv.sublist(3), ['knowledge', 'sync']);
    expect(commands.last.argv, [
      'dart',
      'run',
      'tools/checks/check_dart_desktop.dart',
    ]);
    expect(
      commands.where((cmd) => cmd.argv.contains('test')).map((cmd) => cmd.cwd),
      [
        '.',
        'packages/factory_core',
        'packages/factory_cli',
        'packages/factory_quality',
        'extensions/factory_reports',
        'packages/factory_browser',
        'packages/factory_server',
      ],
    );
    for (final cmd in commands) {
      expect(cmd.argv.first, isIn(['dart', 'flutter']));
    }
  });
  test('a Factory self-check cannot approve a release', () {
    final steps = profilePlan(entry)
        .map((cmd) => {...cmd.toJson(), 'status': 'passed', 'exit_code': 0})
        .toList();
    for (final engine in ['dart', null]) {
      expect(
        () => requireReleaseEvidence(
          {
            if (engine != null) 'factoryEngine': engine,
            'head': 'abc',
            'status': 'passed',
            'project': 'softwarefactory',
            'repository': entry['repository'],
            'steps': steps,
          },
          'softwarefactory',
          {...entry, 'head': 'abc'},
          entry,
        ),
        throwsFormatException,
      );
    }
  });
  test('selected checkout cannot inherit operator overrides or credential variables', () {
    final safe = checkoutEnvironment({
      'FACTORY_ROOT': 'x',
      'FACTORY_STATE': 'y',
      'FACTORY_DART_BINARY': 'z',
      'FACTORY_N8N_SHA256': 'x',
      'N8N_ENCRYPTION_KEY': 'private',
      'n8n_user_folder': 'private',
      'GITHUB_TOKEN': 'secret',
      'GIT_DIR': 'other',
      'AUTH_PASSWORD': 'secret',
      'PYTHONPATH': 'x',
      'PUB_CACHE': 'cache',
      'PATH': 'tools',
    });
    expect(safe, {
      'PUB_CACHE': 'cache',
      'PATH': 'tools',
      'FLUTTER_SUPPRESS_ANALYTICS': 'true',
      'DART_SUPPRESS_ANALYTICS': 'true',
      'CI': 'true',
    });
  });
}
