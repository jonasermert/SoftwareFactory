import 'dart:convert';
import 'dart:io';

import 'package:factory_quality/factory_quality.dart';
import 'package:test/test.dart';

Map<String, dynamic> snapshot(
  String commit,
  String text, {
  int count = 1,
  String name = 'lib/main.dart',
}) {
  final row = {
    'code': 'DEPRECATED_MEMBER_USE',
    'severity': 'WARNING',
    'problemMessage': 'Sensitive diagnostic detail',
    'location': {
      'file': '/app/$name',
      'range': {
        'start': {'offset': text.length - 1, 'line': 1, 'column': 1},
        'end': {'offset': text.length, 'line': 1, 'column': 2},
      },
    },
  };
  return {
    'commit': commit,
    'root': '/app',
    'sources': {name: text},
    'diagnostics': List.generate(count, (_) => row),
  };
}

void main() {
  test('UTF-16 positions include CRLF, emoji and reject split scalars', () {
    expect(analyzerPosition('a\r\n😀b', 5), [2, 3]);
    for (final i in [-1, 4, 7]) {
      expect(() => analyzerPosition('a\r\n😀b', i), throwsFormatException);
    }
  });
  test(
    'duplicates match individually and output redacts source and message',
    () {
      final diff = compareAnalyzer(
        snapshot('a', 'x'),
        snapshot('b', 'private\n😀x', count: 2),
      );
      expect(diff['added'], 1);
      expect(diff['removed'], 0);
      expect(diff['findings'][0]['deprecated'], true);
      expect(diff['findings'][0]['start'], [2, 3]);
      expect(jsonEncode(diff), isNot(contains('private')));
      expect(jsonEncode(diff), isNot(contains('Sensitive')));
      expect(
        compareAnalyzer(
          snapshot('b', 'x', count: 3),
          snapshot('a', 'x'),
        )['removed'],
        2,
      );
    },
  );
  test(
    'resolve exported paths lexically with Windows roots and boundary checks',
    () {
      expect(analyzerRelative(r'C:\app\lib\x.dart', 'C:/app'), 'lib/x.dart');
      expect(analyzerRelative('./lib/x.dart', '/app'), 'lib/x.dart');
      for (final path in [
        '/other/lib/x.dart',
        '../x.dart',
        '/app2/x.dart',
        '/app/../x',
        '/app',
        'C:/app/x',
      ]) {
        expect(() => analyzerRelative(path, '/app'), throwsFormatException);
      }
    },
  );
  test('missing source uses reported line and column and remains distinct', () {
    final next = snapshot('b', 'x')..['sources'] = {};
    final result = compareAnalyzer(snapshot('a', 'x'), next);
    expect(result['unavailable'], ['lib/main.dart']);
    expect(result['added'], 1);
    expect(result['removed'], 1);
    expect(result['findings'][0]['end'], [1, 2]);
  });
  test('prioritize changed lines and put generated output last', () {
    final next = snapshot('b', 'x', name: 'lib/a.g.dart');
    for (final name in ['lib/b.dart', 'lib/z.dart']) {
      final extra = snapshot('b', 'x', name: name);
      next['sources'].addAll(extra['sources']);
      next['diagnostics'].addAll(extra['diagnostics']);
    }
    next['changedLines'] = {
      'lib/z.dart': [1],
    };
    final diff = compareAnalyzer(snapshot('a', 'x', count: 0), next);
    expect(diff['generated'], 1);
    expect(
      [for (final row in diff['findings']) row['file']],
      ['lib/z.dart', 'lib/b.dart', 'lib/a.g.dart'],
    );
  });
  test(
    'CLI emits only the result and fails closed for invalid evidence',
    () async {
      final dir = Directory.systemTemp.createTempSync('analyzer test ');
      addTearDown(() => dir.delete(recursive: true));
      final a = File('${dir.path}/old.json')
        ..writeAsStringSync(jsonEncode(snapshot('a', 'x')));
      final b = File('${dir.path}/new.json')
        ..writeAsStringSync(jsonEncode(snapshot('b', 'private\nx')));
      Future<ProcessResult> run() => Process.run(Platform.resolvedExecutable, [
        'packages/factory_cli/bin/factory.dart',
        'analyzer-diff',
        a.path,
        b.path,
      ], workingDirectory: '../..');
      final ok = await run();
      expect(ok.exitCode, 0, reason: ok.stderr);
      expect(jsonDecode(ok.stdout)['added'], 0);
      b.writeAsStringSync('{"commit":"private","commit":"b"}');
      final error = await run();
      expect(error.exitCode, 2);
      expect(error.stdout, isEmpty);
      expect(error.stderr, isNot(contains('private')));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
