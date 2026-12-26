import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory temp, root, dest;
  final sdk = File('flutter');
  final copies = <String>[];
  String? fail;
  Future<int> run(
    String binary,
    List<String> args,
    Directory cwd,
    int seconds,
  ) async {
    expect(binary, sdk.path);
    expect(seconds, 1200);
    expect(cwd.path, isNot(root.path));
    expect(File(p.join(cwd.path, 'local')).existsSync(), isFalse);
    if (args.first == 'pub') {
      expect(args, ['pub', 'get', '--offline']);
      return 0;
    }
    copies.add(cwd.path);
    expect(args.take(6), [
      'build',
      'web',
      '--profile',
      '--no-pub',
      '--base-href',
      '/demo/',
    ]);
    final suffix = args.contains('--wasm') ? 'wasm' : 'js';
    final out = Directory(p.join(cwd.path, 'build', 'web'))
      ..createSync(recursive: true);
    File(p.join(out.path, 'index.html')).writeAsStringSync('app');
    File(p.join(out.path, '.env')).writeAsStringSync('secret');
    if (fail != suffix)
      File(p.join(out.path, 'main.dart.$suffix')).writeAsStringSync('data');
    if (fail == 'late' && suffix == 'wasm') dest.createSync();
    return 0;
  }

  Future<RowData> build({String base = '/demo/'}) =>
      buildWebPair(root, dest, sdk, base: base, profile: true, run: run);
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('web pair ');
    root = Directory(p.join(temp.path, 'app'))..createSync();
    dest = Directory(p.join(temp.path, 'out'));
    fail = null;
    copies.clear();
    for (final args in [
      ['init', '-q'],
      [
        '-c',
        'user.name=t',
        '-c',
        'user.email=t@example.invalid',
        '-c',
        'commit.gpgsign=false',
        'commit',
        '-qm',
        'fixture',
        '--allow-empty',
      ],
    ]) {
      expect(
        (await Process.run('git', args, workingDirectory: root.path)).exitCode,
        0,
      );
    }
    File(p.join(root.path, 'local')).writeAsStringSync('private');
  });
  tearDown(() async => temp.delete(recursive: true));
  test(
    'two independent clones publish one complete pair and matching checksums',
    () async {
      final result = await build();
      expect(copies.toSet(), hasLength(2));
      expect(
        jsonDecode(File(p.join(dest.path, 'manifest.json')).readAsStringSync()),
        result,
      );
      for (final target in ['js', 'wasm']) {
        final data = result['targets'][target];
        expect(
          data['files'].keys,
          unorderedEquals(['index.html', 'main.dart.$target']),
        );
        expect(
          data['files'],
          WebSnapshot(Directory(p.join(dest.path, target))).manifest,
        );
        expect(File(p.join(dest.path, target, '.env')).existsSync(), isFalse);
        expect((data['args'] as List).contains('--wasm'), target == 'wasm');
      }
      await expectLater(build(), throwsA(isA<Denied>()));
    },
  );
  test('no partial output with missing Wasm entry', () async {
    fail = 'wasm';
    await expectLater(build(), throwsA(isA<Denied>()));
    expect(dest.existsSync(), isFalse);
  });
  test('validate base and destination before SDK execution', () async {
    for (final base in ['demo', '/../', '//', '/demo/?/']) {
      await expectLater(build(base: base), throwsA(isA<Denied>()));
    }
    dest = Directory(p.join(root.path, 'artifacts'));
    await expectLater(build(), throwsA(isA<Denied>()));
    expect(copies, isEmpty);
  });
  test('an empty directory created at publish time is preserved', () async {
    fail = 'late';
    await expectLater(build(), throwsA(isA<Denied>()));
    expect(dest.listSync(), isEmpty);
  });
}
