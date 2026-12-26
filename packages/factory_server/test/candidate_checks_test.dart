import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, repo;
  late String base;
  Future<String> git(List<String> args, {Directory? cwd}) async {
    final result = await Process.run('git', [
      '-c',
      'user.name=Tests',
      '-c',
      'user.email=test@example.invalid',
      '-c',
      'core.autocrlf=false',
      ...args,
    ], workingDirectory: (cwd ?? repo).path);
    expect(result.exitCode, 0, reason: result.stderr);
    return result.stdout.toString().trim();
  }

  File file(String name) => File(p.join(repo.path, p.fromUri(name)));
  const golden = 'test/goldens/demo.png';
  void png(int color) {
    final image = img.Image(width: 1, height: 1)
      ..setPixelRgb(0, 0, color, 0, 0);
    file(golden)
      ..createSync(recursive: true)
      ..writeAsBytesSync(img.encodePng(image));
  }

  setUp(() async {
    root = Directory(
      (await Directory.systemTemp.createTemp('candidate checks '))
          .resolveSymbolicLinksSync(),
    );
    repo = Directory(p.join(root.path, 'app'))..createSync();
    await git(['init', '-q']);
    png(10);
    file('a.dart').writeAsStringSync('😀x\n');
    await git(['add', '.']);
    await git(['commit', '-qm', 'base']);
    base = await git(['rev-parse', 'HEAD']);
  });
  tearDown(() => root.delete(recursive: true));
  Future<String> branch(String name, String path) async {
    await git(['checkout', '-b', name, base]);
    file(path).writeAsStringSync(name);
    await git(['add', path]);
    await git(['commit', '-qm', name]);
    return git(['rev-parse', 'HEAD']);
  }

  test('test candidates and combination in independent copies without remotes or original changes', () async {
    final heads = [await branch('first', 'a'), await branch('second', 'b')];
    final seen = <Directory>[];
    Future<int> check(Directory dir) async {
      seen.add(dir);
      expect(await git(['remote'], cwd: dir), isEmpty);
      final scratch = File(p.join(dir.path, 'scratch'));
      expect(scratch.existsSync(), false);
      scratch.writeAsStringSync('local');
      return File(p.join(dir.path, 'a')).existsSync() &&
              File(p.join(dir.path, 'b')).existsSync()
          ? 1
          : 0;
    }

    final result = await combineCandidates(repo, base, heads, test: check);
    expect(result['status'], 'combined-failed');
    expect(seen.map((d) => d.path).toSet(), hasLength(3));
    expect(seen.any((d) => d.existsSync()), false);
    expect(await git(['rev-parse', 'HEAD']), heads.last);
    expect(await git(['status', '--porcelain']), isEmpty);
    final passed = await combineCandidates(
      repo,
      base,
      heads,
      test: (_) async => 0,
    );
    expect(passed['combined'], result['combined']);
    expect(passed['status'], 'passed');
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('report conflicts, invalid ids and early failures', () async {
    final heads = [await branch('first', 'a'), await branch('second', 'a')];
    final result = await combineCandidates(repo, base, heads);
    expect(result['conflicts'], ['a']);
    expect(result['status'], 'conflict');
    await expectLater(
      combineCandidates(repo, base, ['--help']),
      throwsA(anything),
    );
    final failed = await combineCandidates(
      repo,
      base,
      heads,
      test: (_) async => 3,
    );
    expect(failed['status'], 'candidate-failed');
    expect(failed['candidates'], hasLength(1));
  }, timeout: const Timeout(Duration(minutes: 2)));
  test(
    'binary PNG patch selects one tracked file and reverses cleanly',
    () async {
      png(128);
      file('a.dart').writeAsStringSync('unrelated');
      final target = File(p.join(root.path, 'change.patch'));
      await exportGoldenPatch(repo, target, [golden]);
      final patch = target.readAsStringSync();
      expect(patch, contains('GIT binary patch'));
      expect(patch, isNot(contains('unrelated')));
      await git(['apply', '--reverse', '--check', target.path]);
      await expectLater(
        exportGoldenPatch(repo, target, [golden]),
        throwsA(isA<Denied>()),
      );
      expect(target.readAsStringSync(), patch);
    },
  );
  test('reject invalid, untracked, duplicate and unchanged PNGs and internal targets', () async {
    final target = File(p.join(root.path, 'change.patch'));
    file('test/goldens/fake.png').writeAsStringSync('text');
    file(golden).copySync(file('test/goldens/new.png').path);
    for (final selection in [
      [golden],
      ['a.dart'],
      [golden, golden],
      ['test/goldens/fake.png'],
      ['test/goldens/new.png'],
    ]) {
      await expectLater(
        exportGoldenPatch(repo, target, selection),
        throwsA(isA<Denied>()),
      );
    }
    png(99);
    await expectLater(
      exportGoldenPatch(repo, file('new.patch'), [golden]),
      throwsA(isA<Denied>()),
    );
    expect(target.existsSync(), false);
  });
  test(
    'only a clean current checkout and valid UTF-16 position can be opened',
    () async {
      final finding = <String, dynamic>{
        'severity': 'error',
        'file': 'a.dart',
        'start': [1, 3],
      };
      final report = <String, dynamic>{
        'head': base,
        'findings': [finding],
      };
      expect(
        await diagnosticLocation(repo, report),
        '${file('a.dart').path}:1:3',
      );
      for (final bad in [
        {'file': '../a.dart'},
        {
          'start': [2, 2],
        },
        {
          'start': [1, 0],
        },
        {
          'start': [1, 5],
        },
      ]) {
        await expectLater(
          diagnosticLocation(repo, {
            ...report,
            'findings': [
              {...finding, ...bad},
            ],
          }),
          throwsA(anything),
        );
      }
      await expectLater(
        diagnosticLocation(repo, {...report, 'head': 'a' * 40}),
        throwsA(isA<Denied>()),
      );
      file('a.dart').writeAsStringSync('edited');
      await expectLater(
        diagnosticLocation(repo, report),
        throwsA(isA<Denied>()),
      );
    },
  );
}
