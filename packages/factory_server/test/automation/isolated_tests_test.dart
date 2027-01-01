import 'dart:async';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late String head;
  late Map<String, dynamic> config;
  late Map<String, dynamic> packages;
  String git(List<String> args) {
    final result = Process.runSync('git', args, workingDirectory: root.path);
    expect(result.exitCode, 0, reason: result.stderr);
    return (result.stdout as String).trim();
  }

  void put(Directory dir, String path, String text) {
    File(p.join(dir.path, path))
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  String source(Directory dir) =>
      File(p.join(dir.path, 'lib', 'a.dart')).readAsStringSync();

  setUp(() {
    root = Directory.systemTemp.createTempSync('check-');
    addTearDown(() => root.deleteSync(recursive: true));
    git(['init', '-q']);
    packages = {};
    for (final name in ['shared', 'other', 'app']) {
      put(root, '$name/pubspec.yaml', 'name: $name\n');
      packages[name] = {
        'path': name,
        'sdk': 'dart',
        'after': [if (name == 'app') 'shared'],
      };
    }
    put(root, 'lib/a.dart', 'if (x > 0) {\n}\nif (y == 0) {\n}\n');
    put(root, 'test/a_test.dart', 'void main() {}\n');
    git(['add', '.']);
    git([
      '-c',
      'user.name=fixture',
      '-c',
      'user.email=test@example.invalid',
      'commit',
      '-qm',
      'sample',
    ]);
    head = git(['rev-parse', 'HEAD']);
    config = {
      'selection': {
        'project': 'app',
        'commit': head,
        'fullReasons': ['critical'],
        'forceNext': true,
        'missed': [],
        'selected': ['one'],
      },
      'paths': {'one': 'test/a_test.dart'},
      'project': 'app',
      'seed': 42,
      'minimum': 2,
    };
  });

  test('test machine requires visible execution, completion and matching exit status', () {
    final events = MutationEvents()
      ..add('warning')
      ..add('[]')
      ..add('{"type":"testDone","hidden":true}')
      ..add('{"type":"testDone","skipped":true}');
    expect(events.result(0), 'unknown');
    events.add('{"type":"testDone","result":"success"}');
    expect(events.result(0), 'unknown');
    events.add('{"type":"done"}');
    expect(events.result(0), 'passed');
    expect(events.result(1), 'unknown');
    events.add('{"type":"testDone","result":"failure"}');
    expect(events.result(1), 'failed');
    expect(events.result(0), 'unknown');
  });
  test('exactly one mutation per copy, unchanged original, passing baseline required', () async {
    final original = source(root);
    final copies = <String>{};
    final result = await mutationCheck(root, 'lib/a.dart', [1, 3], (
      copy,
    ) async {
      copies.add(copy.path);
      expect(
        source(copy).contains('x <=') && source(copy).contains('y !='),
        isFalse,
      );
      return source(copy).contains('x <=') ? 'failed' : 'passed';
    });
    expect(
      [for (final row in result['mutations']) row['result']],
      ['killed', 'survived'],
    );
    expect(copies.length, 3);
    expect(copies.any((path) => Directory(path).existsSync()), isFalse);
    expect(source(root), original);
    await expectLater(
      mutationCheck(root, 'lib/a.dart', [1], (dir) async => 'failed'),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      mutationCheck(root, 'lib/../a.dart', [1], (dir) async => 'passed'),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      mutationCheck(root, 'lib/a.dart', [1, 1], (dir) async => 'passed'),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      mutationCheck(root, 'lib/a.dart', [2], (dir) async => 'passed'),
      throwsA(isA<Denied>()),
    );
  });
  test(
    'risk falls back to full run and replays seed twice before adjacent seed',
    () async {
      final seen = <String>{};
      final result = await repeatFlutter(root, config, (copy, args) async {
        if (args.contains('pub')) {
          expect(args, ['flutter', 'pub', 'get', '--offline']);
          put(copy, 'pubspec.lock', 'fixed');
        } else {
          expect(args, isNot(contains('test/a_test.dart')));
          seen.add(copy.path);
        }
        return 0;
      });
      expect(result['passed'], isTrue);
      expect([for (final row in result['runs']) row['seed']], [42, 42, 43]);
      expect(result['selection']['fullReasons'], [
        'critical',
        'regression-risk',
      ]);
      expect(seen.length, 3);
      expect(seen.any((path) => Directory(path).existsSync()), isFalse);
      config['selection']
        ..['forceNext'] = false
        ..['fullReasons'] = [];
      expect(selectRepeatedTests(config, head)['files'], ['test/a_test.dart']);
      config['selection']['project'] = 'other';
      expect(() => selectRepeatedTests(config, head), throwsA(isA<Denied>()));
    },
  );
  test(
    'selected tests are checked inside the copy and lock drift is fatal',
    () async {
      (config['selection'] as Map).addAll(<String, Object>{
        'forceNext': false,
        'fullReasons': [],
      });
      var calls = 0;
      await expectLater(
        repeatFlutter(root, config, (copy, args) async {
          if (args.contains('pub')) {
            put(copy, 'pubspec.lock', 'lock-${calls++}');
          } else {
            expect(args.last, 'test/a_test.dart');
          }
          return 0;
        }),
        throwsA(isA<Denied>().having((e) => e.reason, 'reason', 'lock drift')),
      );
      config['paths']['one'] = 'test/../secret_test.dart';
      expect(() => selectRepeatedTests(config, head), throwsA(isA<Denied>()));
      config['paths'].clear();
      expect(selectRepeatedTests(config, head)['fullReasons'], [
        'empty',
        'missing-file',
      ]);
    },
  );
  test(
    'parallel package checks block dependants after a minimum regression',
    () async {
      final paths = <String>{};
      final resolvers = <String, Completer<void>>{};
      final result = await monorepoChecks(root, packages, 2, (
        copy,
        args,
      ) async {
        if (args[1] == 'pub') {
          final command = args[2];
          if (resolvers.containsKey(command)) {
            resolvers[command]!.complete();
          } else {
            await (resolvers[command] = Completer<void>()).future.timeout(
              const Duration(seconds: 30),
            );
          }
          put(copy, 'pubspec.lock', command);
          return 0;
        }
        paths.add(copy.path);
        final command = File(p.join(copy.path, 'pubspec.lock'))
            .readAsStringSync();
        return p.basename(copy.path) == 'shared' && command == 'downgrade'
            ? 1
            : 0;
      });
      expect(paths.length, 4);
      expect(paths.any((path) => Directory(path).existsSync()), isFalse);
      expect(result['waves'], [
        {'0': 'other', '1': 'shared'},
        {'0': 'app'},
      ]);
      expect(result['passed'], isFalse);
      expect(result['packages']['shared']['regression'], isTrue);
      expect(result['packages']['other']['passed'], isTrue);
      expect(result['packages']['app']['blocked'], ['shared']);
      expect(git(['status', '--porcelain']), '');
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test(
    'reject aliases, escapes, dependency cycles and excess concurrency',
    () async {
      var calls = 0;
      Future<int> run(Directory copy, List<String> args) async => ++calls;
      await expectLater(
        monorepoChecks(root, packages, 5, run),
        throwsA(isA<Denied>()),
      );
      for (final value in ['shared/.', '../other', 'C:/other', '/app']) {
        packages['app']['path'] = value;
        await expectLater(
          monorepoChecks(root, packages, 1, run),
          throwsA(isA<Denied>()),
        );
      }
      packages['app']['path'] = 'app';
      packages['shared']['after'] = ['app'];
      await expectLater(
        monorepoChecks(root, packages, 2, run),
        throwsA(anything),
      );
      expect(calls, 0);
    },
  );
}
