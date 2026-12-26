import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, output;
  late File spec, jar;
  late String digest;
  late List<List<String>> calls;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('client fixture ');
    root = Directory(root.resolveSymbolicLinksSync());
    spec = File(p.join(root.path, 'api.json'))
      ..writeAsStringSync('{"paths":{},"openapi":"3.0.0"}');
    jar = File(p.join(root.path, 'tool.jar'))..writeAsStringSync('fixture');
    digest = sha256.convert(jar.readAsBytesSync()).toString();
    output = Directory(p.join(root.path, 'output'));
    calls = [];
  });
  tearDown(() => root.delete(recursive: true));
  Future<Map> build({
    String mode = '',
    Directory? baseline,
    Directory? target,
  }) => generateDartClient(
    spec,
    jar,
    target ?? output,
    version: '7',
    sha: digest,
    baseline: baseline,
    run: (args, cwd) async {
      calls.add(args);
      expect(args.first, '-jar');
      expect(args[1], isNot(jar.path));
      if (args.last == 'version') return mode == 'version' ? '8' : '7';
      expect(args.skip(2), [
        'generate',
        '-g',
        'dart',
        '-i',
        'schema.json',
        '-o',
        'client',
        '--additional-properties=hideGenerationTimestamp=true',
      ]);
      expect(
        File(p.join(cwd.path, 'schema.json')).readAsStringSync(),
        '{"openapi": "3.0.0", "paths": {}}',
      );
      final dir = Directory(p.join(cwd.path, 'client', 'lib'))
        ..createSync(recursive: true);
      final file = File(p.join(dir.path, 'api.dart'));
      final index = p.basename(cwd.path);
      if (mode == 'empty') return '';
      if (mode == 'link') {
        Link(file.path).createSync(spec.path);
        return '';
      }
      file.writeAsStringSync(
        mode == 'drift'
            ? index
            : 'class Api {}' + (index == '0' ? '\r\n' : '\n'),
      );
      if (mode == 'binary')
        File(p.join(dir.path, 'icon.bin'))
            .writeAsStringSync(index == '0' ? '\r\n' : '\n');
      if (mode == 'collision' && index == '1') {
        output.createSync();
        File(p.join(output.path, 'keep')).writeAsStringSync('user');
      }
      return '';
    },
  );
  test(
    'two staged runs preserve source bytes, normalized hashes and baseline',
    () async {
      final result = await build();
      expect(calls, hasLength(3));
      expect(result['changed'], ['lib/api.dart']);
      expect(
        File(p.join(output.path, 'lib', 'api.dart')).readAsStringSync(),
        'class Api {}\r\n',
      );
      expect(
        result['files']['lib/api.dart'],
        sha256.convert(utf8.encode('class Api {}\n')).toString(),
      );
      final second = await build(
        baseline: output,
        target: Directory(p.join(root.path, 'second')),
      );
      expect(second['changed'], isEmpty);
      await expectLater(build(), throwsA(isA<Denied>()));
    },
  );
  for (final mode in [
    'drift',
    'binary',
    'empty',
    'version',
    if (!Platform.isWindows) 'link',
  ]) {
    test('reject $mode before publishing', () async {
      await expectLater(build(mode: mode), throwsA(isA<Denied>()));
      expect(output.existsSync(), false);
      expect(root.listSync(), hasLength(2));
    });
  }
  test('do not run a changed tool or process nonlocal references', () async {
    spec.writeAsStringSync(
      r'{"openapi":"3.0.0","paths":{"$ref":"other.json"}}',
    );
    await expectLater(build(), throwsFormatException);
    jar.writeAsStringSync('changed');
    await expectLater(build(), throwsA(isA<Denied>()));
    expect(calls, isEmpty);
  });
  test(
    'a destination created while generating wins without replacement',
    () async {
      await expectLater(build(mode: 'collision'), throwsA(anything));
      expect(File(p.join(output.path, 'keep')).readAsStringSync(), 'user');
      expect(output.listSync(), hasLength(1));
    },
  );
}
