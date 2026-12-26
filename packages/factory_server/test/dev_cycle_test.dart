import 'dart:async';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, repo, sdk;
  File file(String name) => File(p.join(repo.path, p.fromUri(name)));
  void write(String name, String source) {
    file(name)
      ..createSync(recursive: true)
      ..writeAsStringSync(source);
  }

  Future<void> git(List<String> args) async {
    final result = await Process.run('git', [
      '-c',
      'user.name=Tests',
      '-c',
      'user.email=test@example.invalid',
      ...args,
    ], workingDirectory: repo.path);
    expect(result.exitCode, 0, reason: result.stderr);
  }

  setUp(() async {
    root = Directory(
      (await Directory.systemTemp.createTemp('watch changes '))
          .resolveSymbolicLinksSync(),
    );
    repo = Directory(p.join(root.path, 'repo'))..createSync();
    sdk = Directory(p.join(root.path, 'sdk'));
    for (final path in [
      'flutter_tools.snapshot',
      'dart-sdk/bin/dart',
      'dart-sdk/bin/dart.exe',
    ]) {
      File(p.join(sdk.path, 'bin', 'cache', p.fromUri(path)))
          .createSync(recursive: true);
    }
    write('a/pubspec.yaml', 'name: a');
    write('a/lib/a.dart', 'int n=1;');
    write('b/pubspec.yaml', 'name: b');
    write('b/lib/b.dart', "export 'package:a/a.dart';");
    write('b/test/b_test.dart', "import '../lib/b.dart';");
    write('c/pubspec.yaml', 'name: c');
    write('c/lib/c.dart', 'int c=1;');
    await git(['init', '-q']);
    await git(['add', '.']);
    await git(['commit', '-qm', 'initial']);
  });
  tearDown(() => root.delete(recursive: true));
  test('old and new import chains span packages and exclude generated or nested sources', () async {
    final before = await DevSnapshot.read(repo);
    write('a/lib/a.g.dart', 'generated');
    write('a/build/lib/b.dart', 'ignored');
    write('nested/.git/config', 'ignored');
    write('nested/pubspec.yaml', 'name: ignored');
    expect((await DevSnapshot.read(repo)).fingerprint, before.fingerprint);
    file('a/lib/a.dart').deleteSync();
    final current = await DevSnapshot.read(repo);
    expect(current.changesFrom(before)['packages'], {
      'a': [],
      'b': ['test/b_test.dart'],
    });
    await git(['checkout', '-b', 'other']);
    final changed = (await DevSnapshot.read(repo)).changesFrom(current);
    expect(changed['full'], true);
    expect(changed['packages'].keys, contains('c'));
  });
  test('coalesce a burst, retain latency and retry stale batches', () async {
    final before = await DevSnapshot.read(repo);
    final state = DevChanges(before, const Duration(milliseconds: 400));
    write('a/lib/a.dart', 'int n=2;');
    expect(state.observe(await DevSnapshot.read(repo), Duration.zero), isNull);
    write('a/lib/a.dart', 'int n=3;');
    final latest = await DevSnapshot.read(repo);
    expect(state.observe(latest, const Duration(milliseconds: 250)), isNull);
    final batch = state.observe(latest, const Duration(milliseconds: 750))!;
    expect(batch['feedbackMs'], 750);
    expect(batch['fingerprint'], latest.fingerprint);
    state.retry(const Duration(milliseconds: 800));
    expect(
      state.observe(latest, const Duration(milliseconds: 1300))!['changed'],
      ['a/lib/a.dart'],
    );
  });
  test(
    'stop a running child and discard its result on revision drift',
    () async {
      final old = await DevSnapshot.read(repo);
      write('a/lib/a.dart', 'int n=2;');
      final current = await DevSnapshot.read(repo);
      var reads = 0, stopped = false;
      final result = await executeDevChanges(
        repo,
        sdk,
        current.changesFrom(old),
        () async => ++reads == 1 ? current.fingerprint : 'other',
        interval: const Duration(milliseconds: 5),
        run: (dir, args, env, stop) async {
          await stop.whenCancelled.timeout(const Duration(seconds: 3));
          stopped = true;
          throw const Cancelled();
        },
      );
      expect(result, {'state': 'stale', 'results': []});
      expect(stopped, true);
    },
  );
  test(
    'run fixed Flutter argv for affected packages and retain nonzero results',
    () async {
      final old = await DevSnapshot.read(repo);
      write('a/lib/a.dart', 'int n=2;');
      final current = await DevSnapshot.read(repo);
      final calls = <List<String>>[];
      final result = await executeDevChanges(
        repo,
        sdk,
        current.changesFrom(old),
        () async => current.fingerprint,
        interval: const Duration(milliseconds: 1),
        run: (dir, args, env, stop) async {
          expect(env['FLUTTER_ROOT'], sdk.path);
          calls.add([p.basename(dir.path), ...args.skip(3)]);
          return args.contains('test') ? 1 : 0;
        },
      );
      expect(calls, [
        ['a', 'analyze', '--no-pub'],
        ['b', 'analyze', '--no-pub'],
        ['b', 'test', '--no-pub', 'test/b_test.dart'],
      ]);
      expect(result['state'], 'failed');
    },
  );
  test('reject duplicate packages and external package paths', () async {
    write('c/pubspec.yaml', 'name: a');
    await expectLater(DevSnapshot.read(repo), throwsA(isA<Denied>()));
    await expectLater(
      executeDevChanges(repo, sdk, {
        'packages': {'../sdk': <String>[]},
        'fingerprint': 'same',
      }, () async => 'same'),
      throwsA(isA<Denied>()),
    );
  });
}
