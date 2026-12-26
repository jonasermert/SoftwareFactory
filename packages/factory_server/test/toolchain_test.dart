import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, cache;
  late List<Directory> projects;
  late List<String> entries;
  late File lock, policy;
  File pin(int i) => File(p.join(projects[i].path, '.fvmrc'));
  setUp(() async {
    root = Directory(
      (await Directory.systemTemp.createTemp('pair of SDKs '))
          .resolveSymbolicLinksSync(),
    );
    cache = Directory(p.join(root.path, 'cache'));
    lock = File(p.join(root.path, 'pair.json'));
    policy = File(p.join(root.path, 'hosts.json'));
    projects = [];
    entries = [];
    for (final (i, flutter) in ['3.41.0', '3.44.0'].indexed) {
      final sdk = Directory(p.join(root.path, 'sdk$i'));
      final folder = p.join(sdk.path, 'bin', 'cache');
      File(
        p.join(
          folder,
          'dart-sdk',
          'bin',
          Platform.isWindows ? 'dart.exe' : 'dart',
        ),
      ).createSync(recursive: true);
      File(p.join(folder, 'flutter_tools.snapshot')).createSync();
      File(p.join(folder, 'flutter.version.json')).writeAsStringSync(
        jsonEncode({
          'frameworkVersion': flutter,
          'dartSdkVersion': i == 0 ? '3.11.0' : '3.12.0',
          'frameworkRevision': '$i' * 40,
        }),
      );
      entries.add('local$i=${sdk.path}');
      projects.add(Directory(p.join(root.path, 'app$i'))..createSync());
      File(p.join(projects.last.path, 'pubspec.yaml')).writeAsStringSync(
        "name: example\nenvironment:\n  sdk: ^3.11.0\n  flutter: '>=3.40.0 <4.0.0'\n",
      );
    }
  });
  tearDown(() => root.delete(recursive: true));

  test('stable version constraints and zero-major caret boundaries', () {
    expect(acceptsStable('0.3.0', '^0.2.0'), false);
    expect(acceptsStable('0.0.2', '^0.0.1'), false);
    expect(acceptsStable('4.0.0', '^3.9.0'), false);
    expect(acceptsStable('3.12.0', '>=3.9.0 <=3.12.0'), true);
    for (final invalid in ['stable', '', '>=4.0.0 invalid', '3.0.0-beta']) {
      expect(() => acceptsStable('3.12.0', invalid), throwsA(isA<Denied>()));
    }
  });
  test(
    'prefer highest compatible, pin per project and reject lock replacement',
    () async {
      pin(0).writeAsStringSync('{"flutter":"3.41.0"}');
      final report = await resolveToolchains(
        projects,
        entries,
        lock,
        cache: cache,
      );
      expect(report['projects'][0]['sdk']['dart'], '3.11.0');
      expect(report['projects'][1]['sdk']['dart'], '3.12.0');
      expect((report['pubCaches'] as List).toSet(), hasLength(2));
      final saved = lock.readAsStringSync();
      await expectLater(
        resolveToolchains(projects, entries, lock),
        throwsA(anything),
      );
      expect(lock.readAsStringSync(), saved);
      File(p.join(projects[0].path, '.fvm', 'fvm_config.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync('{"flutterSdkVersion":"3.44.0"}');
      await expectLater(
        resolveToolchains(projects, entries, File(p.join(root.path, 'other'))),
        throwsA(isA<Denied>()),
      );
    },
  );
  test(
    'isolated parallel builds and manifest drift check before either command',
    () async {
      pin(0).writeAsStringSync('{"flutter":"3.41.0"}');
      await resolveToolchains(projects, entries, lock, cache: cache);
      final started = Completer<void>();
      final paths = <String, Set<String>>{};
      final commands = <List<String>>[];
      Future<int> run(
        Directory root,
        List<String> args,
        Map<String, String> env,
      ) async {
        commands.add(args.skip(3).toList());
        expect(p.isWithin(env['FLUTTER_ROOT']!, args.first), true);
        expect(env.containsKey('GITHUB_TOKEN'), false);
        for (final key in ['FLUTTER_ROOT', 'PUB_CACHE', 'GRADLE_USER_HOME'])
          (paths[key] ??= {}).add(env[key]!);
        if (commands.length == 2) started.complete();
        await started.future.timeout(const Duration(seconds: 3));
        return 0;
      }

      Future<Map> build() => resolveToolchains(
        projects,
        entries,
        lock,
        cache: cache,
        build: true,
        execute: run,
      );
      expect((await build())['both_passed'], true);
      expect(commands, [
        ['pub', 'get', '--offline'],
        ['pub', 'get', '--offline'],
        ['build', 'web', '--no-pub'],
        ['build', 'web', '--no-pub'],
      ]);
      for (final values in paths.values) expect(values, hasLength(2));
      File(p.join(projects[1].path, 'pubspec.yaml'))
          .writeAsStringSync('environment: {sdk: any}');
      await expectLater(build(), throwsA(isA<Denied>()));
      expect(commands, hasLength(4));
    },
  );
  test(
    'host-specific approval, lock drift and isolated failure statuses',
    () async {
      final initial = await resolveToolchains(projects, entries, lock);
      final sdk = initial['projects'][0]['sdk'];
      final host = "${sdk['os']}/${sdk['arch']}";
      policy.writeAsStringSync(
        jsonEncode({
          host: ['local0'],
        }),
      );
      final approved = File(p.join(root.path, 'approved.json'));
      final report = await resolveToolchains(
        projects,
        entries,
        approved,
        hostOrigins: policy,
      );
      expect(report['projects'][0]['sdk']['origin'], 'local0');
      Future<Map> build() => resolveToolchains(
        projects,
        entries,
        approved,
        build: true,
        cache: cache,
        hostOrigins: policy,
        execute: (project, args, env) async {
          if (project.path == projects.first.path)
            throw TimeoutException('expired');
          throw const ProcessException('missing', []);
        },
      );
      final result = await build();
      expect((result['builds'] as List).map((b) => b['code']), [124, 126]);
      expect(result['both_passed'], false);
      policy.writeAsStringSync(
        jsonEncode({
          host: ['local0', 'local1'],
        }),
      );
      await expectLater(build(), throwsA(isA<Denied>()));
      policy.writeAsStringSync('{}');
      await expectLater(build(), throwsA(isA<Denied>()));
    },
  );
  test(
    'reject overlapping roots and internal caches or linked manifests',
    () async {
      await expectLater(
        resolveToolchains([projects.first, projects.first], entries, lock),
        throwsA(isA<Denied>()),
      );
      await expectLater(
        resolveToolchains(
          projects,
          entries,
          lock,
          cache: Directory(p.join(projects.first.path, 'cache')),
        ),
        throwsA(isA<Denied>()),
      );
      if (!Platform.isWindows) {
        Link(pin(0).path)
            .createSync(p.join(projects.last.path, 'pubspec.yaml'));
        await expectLater(
          resolveToolchains(projects, entries, lock),
          throwsA(isA<Denied>()),
        );
      }
      expect(lock.existsSync(), false);
    },
  );
}
