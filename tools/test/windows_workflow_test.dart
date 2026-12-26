import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../windows_release.dart' as rc;

void main() {
  final flow = loadYaml(
    File('.github/workflows/windows.yml').readAsStringSync(),
  );
  final publish = flow['jobs']['publish'];
  test(
    'Windows CMake modes keep the Flutter build identifiers in every locale',
    () {
      final cmake = File('apps/factory_windows/windows/CMakeLists.txt')
          .readAsStringSync();
      final config = RegExp(
        r'^\s*set\(CMAKE_CONFIGURATION_TYPES\s+"([^"]+)"',
        multiLine: true,
      ).firstMatch(cmake);
      expect(config, isNotNull);
      expect(config![1]!.split(';'), ['Debug', 'Profile', 'Release']);
    },
  );
  test('release requires a completed build, main and an explicit trigger', () {
    expect(flow['permissions'], {'contents': 'read'});
    expect(publish['needs'], 'portable');
    expect(publish['if'], contains("github.ref == 'refs/heads/main'"));
    expect(publish['if'], isNot(contains("github.event_name == 'push'")));
    expect(
      publish['if'],
      contains(
        "github.event_name == 'workflow_dispatch' && inputs.publish_windows_rc11",
      ),
    );
    expect(publish['if'], isNot(contains('pull_request')));
    expect(
      flow['on']['workflow_dispatch']['inputs']['publish_windows_rc11']['default'],
      isFalse,
    );
    expect(File(flow['on']['push']['paths'].first).existsSync(), isTrue);
  });

  test('native payload is staged after reinstall and removal', () {
    final steps = flow['jobs']['portable']['steps'] as List;
    expect(
      steps.map((s) => s['run']).whereType<String>(),
      containsAllInOrder([
        'dart run tools/check_dart_desktop.dart --full',
        'dart run tools/dart_distribution.dart windows',
        'dart run tools/check_distribution.dart windows',
        'dart run tools/windows_stage.dart',
      ]),
    );
    expect(steps.toString(), isNot(contains('python')));
    expect(steps.toString(), isNot(contains('-Reference')));
    for (final name in [rc.installer, rc.portable, rc.sums]) {
      expect(
        steps.last['with']['path'],
        contains('.factory/dart-windows/release/$name'),
      );
    }
  });

  if (Platform.isLinux)
    test('execute hosted step offline, refuse forks, branches and damaged downloads', () async {
      final root = await Directory.systemTemp.createTemp('workflow-');
      addTearDown(() => root.delete(recursive: true));
      final dist = Directory(p.join(root.path, 'dist'))..createSync();
      // Only the two test executables are visible. Never pass a token, the
      // operator's home directory or the machine's GitHub client to this process.
      await Link(p.join(root.path, 'sha256sum')).create('/usr/bin/sha256sum');
      final recorder = await File(p.join(root.path, 'recorder.dart'))
          .writeAsString('''
import 'dart:convert';
void main(List<String> args) => print(jsonEncode(args));
''');
      final compile = await Process.run(
        p.join(p.dirname(Platform.resolvedExecutable), 'dart'),
        ['compile', 'exe', recorder.path, '-o', p.join(root.path, 'gh')],
        workingDirectory: root.path,
      );
      expect(compile.exitCode, 0, reason: compile.stderr);
      for (final name in [
        'apps/factory_windows/pubspec.yaml',
        'docs/releases/${rc.tag}.md',
        'tools/windows_release.dart',
      ]) {
        final target = File(p.join(root.path, name));
        target.parent.createSync(recursive: true);
        await File(name).copy(target.path);
      }
      final files = [rc.installer, rc.portable];
      final hashes = StringBuffer();
      for (final name in files) {
        final file = File(p.join(dist.path, name))
          ..writeAsStringSync('fixture');
        hashes.writeln('${await sha256.bind(file.openRead()).first}  $name');
      }
      File(p.join(dist.path, rc.sums)).writeAsStringSync(hashes.toString());
      final command = (publish['steps'].last['run'] as String).trim().split(
        ' ',
      );
      expect(command, ['dart', 'tools/windows_release.dart', 'publish-hosted']);
      final sha = 'a' * 40;
      Future<ProcessResult> run({
        String repo = rc.repository,
        String ref = 'refs/heads/main',
      }) => Process.run(
        p.join(p.dirname(Platform.resolvedExecutable), 'dart'),
        command.skip(1).toList(),
        workingDirectory: root.path,
        includeParentEnvironment: false,
        environment: {
          'PATH': root.path,
          'HOME': root.path,
          'DART_SUPPRESS_ANALYTICS': 'true',
          'GITHUB_ACTIONS': 'true',
          'GITHUB_SHA': sha,
          'GITHUB_REF': ref,
          'GITHUB_REPOSITORY': repo,
        },
      );
      final success = await run();
      expect(success.exitCode, 0, reason: success.stderr);
      expect(jsonDecode(success.stdout.toString()), [
        'release',
        'create',
        rc.tag,
        '--repo',
        rc.repository,
        '--target',
        sha,
        '--prerelease',
        '--latest=false',
        '--title',
        'Software Factory for Windows · ${rc.version}',
        '--notes-file',
        './docs/releases/${rc.tag}.md',
        for (final name in [...files, rc.sums]) 'dist/$name',
      ]);
      Future<void> rejected(Future<ProcessResult> invocation) async {
        final result = await invocation;
        expect(result.exitCode, isNot(0));
        expect(result.stdout, isEmpty);
      }

      await rejected(run(repo: 'example/fork'));
      await rejected(run(ref: 'refs/pull/42/merge'));
      File(p.join(dist.path, rc.installer)).writeAsStringSync('corrupt');
      await rejected(run());
    }, timeout: const Timeout(Duration(minutes: 2)));
}
