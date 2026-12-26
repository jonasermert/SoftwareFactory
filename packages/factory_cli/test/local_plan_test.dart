import 'dart:convert';
import 'dart:io';
import 'package:factory_quality/factory_quality.dart';
import 'package:test/test.dart';

void main() {
  late Directory root, checkout, folder;
  late File manifest;
  setUp(() {
    root = Directory.systemTemp.createTempSync('local preview ');
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/config').createSync();
    File(
      '../../config/settings.yaml',
    ).copySync('${root.path}/config/settings.yaml');
    checkout = Directory('${root.path}/unregistered');
    folder = Directory('${checkout.path}/apps/demo');
    Directory('${folder.path}/lib').createSync(recursive: true);
    manifest = File('${folder.path}/pubspec.yaml')..writeAsStringSync(
      'name: sample\ndependencies:\n  flutter: {sdk: flutter, version: any}\n',
    );
  });
  Future<Map> plan(List<String> args, {int expected = 0}) async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [File('bin/factory.dart').absolute.path, 'plan', ...args],
      workingDirectory: checkout.path,
      environment: {
        'FACTORY_ROOT': root.path,
        'FACTORY_LOCAL_SIGN_IN': '1',
        'FACTORY_STATE': '${root.path}/profile',
        'PATH': root.path,
      },
    );
    expect(
      result.exitCode,
      expected,
      reason: '${result.stderr}\n${result.stdout}',
    );
    expect(Directory('${root.path}/profile').existsSync(), isFalse);
    if (args.first != '--local') {
      expect(result.stdout, isEmpty);
      expect(result.stderr, isNotEmpty);
      return {};
    }
    return jsonDecode(result.stdout as String) as Map;
  }

  test(
    'local Flutter app preview needs neither a registry nor Git, even with a version constraint',
    () async {
      File('${folder.path}/lib/main.dart').createSync();
      final result = await plan([
        '--local',
        checkout.path,
        '--member',
        'apps/demo',
      ]);
      expect(result['project'], 'sample');
      expect(result['local'], true);
      expect(result['head'], isNull);
      expect(result['type'], 'flutter-app');
      final steps = result['steps'] as List;
      expect(
        steps.every(
          (step) => step['cwd'] == 'apps/demo' && step['status'] == 'skipped',
        ),
        isTrue,
      );
      expect(steps.last['argv'], ['flutter', 'test', '--coverage']);
    },
  );
  test(
    'package example uses its own directory even with a broken registry',
    () async {
      File('${root.path}/config/projects.yaml').writeAsStringSync('[broken');
      Directory('${folder.path}/example/test').createSync(recursive: true);
      File('${folder.path}/example/pubspec.yaml').createSync();
      final result = await plan(['--local', folder.path]);
      expect(result['type'], 'flutter-package');
      expect(result['steps'].last['cwd'], 'example');
    },
  );
  test(
    'invalid member, manifest, policy and unknown registered checkout stay blocked',
    () async {
      final args = ['--local', checkout.path, '--member'];
      expect(
        (await plan([...args, '../external'], expected: 1))['status'],
        'blocked',
      );
      manifest.writeAsStringSync('name: sample');
      expect(
        (await plan([...args, 'apps/demo'], expected: 1))['status'],
        'blocked',
      );
      File('${root.path}/config/projects.yaml').writeAsStringSync('[broken');
      await plan(['sample', checkout.path], expected: 1);
      File('${root.path}/config/settings.yaml').writeAsStringSync('version: 0');
      manifest.writeAsStringSync(
        'name: sample\ndependencies: {flutter: {sdk: flutter}}',
      );
      expect(
        (await plan([...args, 'apps/demo'], expected: 1))['status'],
        'blocked',
      );
    },
  );
  test('focused tests follow the profile and stay in the test tree', () {
    const profile = {
      'type': 'flutter-app',
      'focused_tests': ['test/login_test.dart'],
    };
    List<Map> commands(String key) =>
        profilePlan({
          ...profile,
          'name': key,
        }).map((step) => step.toJson()).toList();
    expect(commands('alpha'), commands('beta'));
    expect(
      commands(
        'alpha',
      ).any((step) => step['argv'].contains('test/login_test.dart')),
      isTrue,
    );
    expect(
      () => profilePlan({
        ...profile,
        'focused_tests': ['../x_test.dart'],
      }),
      throwsFormatException,
    );
  });
}
