import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, sample;
  late File trace, symbols;
  late Map<String, dynamic> manifest;
  setUp(() {
    root = Directory(
      Directory.systemTemp.createTempSync('crash-').resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.deleteSync(recursive: true));
    sample = Directory(p.join(root.path, 'sample'));
    trace = File(p.join(root.path, 'trace.txt'))..writeAsStringSync('private');
    symbols = File(p.join(root.path, 'symbols'))..writeAsStringSync('fixture');
    manifest = {
      'build': 'build',
      'sha256': sha256.convert(symbols.readAsBytesSync()).toString(),
    };
  });
  test('only expose indexed frame basenames and unresolved indices', () async {
    final result = await symbolizeCrash(
      trace,
      symbols,
      'build',
      manifest,
      invoke: (args) async {
        expect(args, ['symbolize', '-i', trace.path, '-d', symbols.path]);
        return '#0 private data (/users/private/home.dart:21:9)\n#1 unknown 0xa\nprivate\n  #02 at C:\\private\\test.dart:12';
      },
    );
    expect(result['frames'], [
      {'index': 0, 'location': 'home.dart:21:9'},
      {'index': 1, 'location': null},
      {'index': 2, 'location': 'test.dart:12'},
    ]);
    expect(result['unresolved'], [1]);
    expect(jsonEncode(result), isNot(contains('private')));
  });
  test(
    'bind build, trace size and symbol bytes before invoking the SDK',
    () async {
      Future<String> forbid(List<String> args) async =>
          fail('unexpected execution');
      await expectLater(
        symbolizeCrash(trace, symbols, 'other', manifest, invoke: forbid),
        throwsA(isA<Denied>()),
      );
      await expectLater(
        symbolizeCrash(trace, symbols, 'build', {
          ...manifest,
          'sha256': '0' * 64,
        }, invoke: forbid),
        throwsA(isA<Denied>()),
      );
      trace.writeAsStringSync('X' * 2097153);
      await expectLater(
        symbolizeCrash(trace, symbols, 'build', manifest, invoke: forbid),
        throwsA(isA<Denied>()),
      );
    },
  );
  test('no partial reports from incompatible debug files, missing frames or replaced symbols', () async {
    await expectLater(
      symbolizeCrash(
        trace,
        symbols,
        'build',
        manifest,
        invoke: (_) async => throw const ProcessException(
          'flutter',
          ['symbolize'],
          'unsupported',
          1,
        ),
      ),
      throwsA(isA<ProcessException>()),
    );
    await expectLater(
      symbolizeCrash(
        trace,
        symbols,
        'build',
        manifest,
        invoke: (_) async => 'no frames',
      ),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      symbolizeCrash(
        trace,
        symbols,
        'build',
        manifest,
        invoke: (_) async {
          symbols.writeAsStringSync('replaced');
          return '#0 file.dart:2';
        },
      ),
      throwsA(isA<Denied>()),
    );
  });
  test(
    'discard keys, strings and nested values preserving only input types',
    () {
      final report = reproduceCrash(sample, '3.9.4', 'type', [
        {'private': 42},
        'private',
        true,
        1.9,
        [42],
        null,
      ]);
      expect(report, {'sdk': '3.9.4', 'scenario': 'type', 'count': 6});
      final main = File(p.join(sample.path, 'bin', 'main.dart'))
          .readAsStringSync();
      expect(main, contains('[{}, "sample", false, 1.5, [], null]'));
      expect(main, contains('as String'));
      expect(main, isNot(contains('private')));
      expect(
        () => reproduceCrash(sample, '3.9.4', 'index', []),
        throwsA(isA<Denied>()),
      );
    },
  );
  test(
    'invalid SDK, oversized input and invalid type scenarios leave no files',
    () {
      for (final (version, values) in [
        ('3.0.0\nbad', <Object>[]),
        ('3.0.0', ['private']),
        ('3.0.0', <Object>[]),
        ('3.0.0', List.filled(65, 1)),
      ]) {
        expect(
          () => reproduceCrash(sample, version, 'type', values),
          throwsA(anything),
        );
        expect(sample.existsSync(), isFalse);
      }
      reproduceCrash(sample, '3.9.4', 'index', []);
      expect(
        File(p.join(sample.path, 'bin', 'main.dart')).readAsStringSync(),
        contains('values[values.length]'),
      );
    },
  );
}
