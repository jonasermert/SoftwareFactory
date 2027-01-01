// Ports tests/test_consumer_pair.py and tests/test_consumer_trial.py.
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const names = ['alpha', 'beta', 'shared'];
  final profiles = {
    for (final name in names)
      name: {
        'name': name,
        'type': 'flutter',
        'repository': 'sample_apps/$name',
      },
  };
  final repos = <String, Directory>{};
  final heads = <String, String>{};

  Future<String> git(Directory root, List<String> args) async {
    final r = await Process.run('git', args, workingDirectory: root.path);
    expect(r.exitCode, 0, reason: r.stderr);
    return (r.stdout as String).trim();
  }

  setUpAll(() async {
    final temp = await Directory.systemTemp.createTemp('consumer-pair-');
    addTearDown(() => temp.delete(recursive: true));
    for (final name in names) {
      final dir = repos[name] = await Directory('${temp.path}/$name').create();
      await git(dir, ['init', '-q']);
      await git(dir, [
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/$name.git',
      ]);
      File('${dir.path}/pubspec.yaml').writeAsStringSync(
        'name: $name\n${name == 'shared' ? '' : 'dependencies:\n  shared: any\n'}',
      );
      File('${dir.path}/pubspec.lock').writeAsStringSync('packages: {}\n');
      File('${dir.path}/test/card_test.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('void main() {}\n');
      await git(dir, ['add', '.']);
      await git(dir, [
        '-c',
        'user.name=Trial',
        '-c',
        'user.email=test@example.invalid',
        'commit',
        '-qm',
        'fixture',
      ]);
      heads[name] = await git(dir, ['rev-parse', 'HEAD']);
    }
  });

  for (final name in ['alpha', 'beta']) {
    test(
      '$name preserves both checkouts on completion and cancellation',
      () async {
        final sources = <String>{};
        final copies = <String>{};
        final calls = <String>[];
        Future<RowData> trial({required bool interrupt}) => consumerTrial(
          {
            'consumer': name,
            'provider': 'shared',
            'consumerHead': heads[name],
            'providerHead': heads['shared'],
            'widgetTests': ['test/card_test.dart'],
          },
          repos[name]!,
          repos['shared']!,
          profiles,
          execute: (cwd, args) async {
            expect(
              repos.values.map((d) => d.resolveSymbolicLinksSync()),
              isNot(contains(cwd.path)),
            );
            sources.add(cwd.path);
            final override = File('${cwd.path}/pubspec_overrides.yaml');
            final candidate = override.existsSync();
            calls.add('${candidate ? 'candidate' : 'base'} ${args.first}');
            if (candidate) {
              final path =
                  jsonDecode(
                        override.readAsStringSync(),
                      )['dependency_overrides']['shared']['path']
                      as String;
              expect(path, isNot(repos['shared']!.resolveSymbolicLinksSync()));
              expect(
                await git(Directory(path), ['rev-parse', 'HEAD']),
                heads['shared'],
              );
              copies.add(path);
            }
            if (args.first == 'pub') {
              expect(args, ['pub', 'get', '--offline']);
              final lock = File('${cwd.path}/pubspec.lock');
              expect(lock.readAsStringSync(), 'packages: {}\n');
              lock.writeAsStringSync('edited');
              if (interrupt && candidate) throw const _TrialInterrupted();
              return 0;
            }
            expect(args, ['test', 'test/card_test.dart']);
            return candidate && name == 'beta' ? 1 : 0;
          },
        );
        final result = await trial(interrupt: false);
        expect(
          consumerVerdict(result['base'], result['candidate']),
          name == 'beta' ? 'Regression' : 'Stable',
        );
        expect(calls, [
          'base pub',
          'base test',
          'candidate pub',
          'candidate test',
        ]);
        calls.clear();
        await expectLater(
          trial(interrupt: true),
          throwsA(isA<_TrialInterrupted>()),
        );
        expect(calls, ['base pub', 'base test', 'candidate pub']);
        expect(sources, hasLength(4));
        expect(copies, hasLength(2));
        for (final path in {...sources, ...copies}) {
          expect(Directory(path).existsSync(), isFalse);
        }
        for (final entry in repos.entries) {
          expect(await git(entry.value, ['status', '--porcelain']), isEmpty);
          expect(
            await git(entry.value, ['rev-parse', 'HEAD']),
            heads[entry.key],
          );
        }
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}

class _TrialInterrupted implements Exception {
  const _TrialInterrupted();
}
