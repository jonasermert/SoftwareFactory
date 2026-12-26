import 'dart:io';

import 'package:factory_quality/factory_quality.dart';
import 'package:test/test.dart';

void main() {
  const row = {
    'directory': '/work',
    'status': 'failed',
    'mode': 'test',
    'id': 'sample',
    'seconds': 4.5,
  };
  test(
    'multiple Windows failures retain exact rerun targets and source positions',
    () {
      const log = r'''00:01 +0 -1: C:\My App\test\a_test.dart: cost (+) $5 [E]
  Expected: 42
  package:demo/src/item.dart 23:4  price
  test\a_test.dart 3:8 main
00:02 +0 -2: C:\My App\test\b_test.dart: load [E]
  TimeoutException
  file:///C:/My%20App/test/b_test.dart:9:4''';
      final results = parseFindings(
        {...row, 'directory': r'C:\My App'},
        log,
        'demo',
      );
      expect(results, hasLength(2));
      expect(results.first['locations'], [
        {'file': 'lib/src/item.dart', 'line': 23, 'column': 4},
        {'file': 'test/a_test.dart', 'line': 3, 'column': 8},
      ]);
      final dir = Directory.systemTemp.createTempSync('diagnosis-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/test/a_test.dart').createSync(recursive: true);
      expect(targetArgs(dir, results.first['target']), [
        r'--name=^cost \(\+\) \$5$',
        'test/a_test.dart',
      ]);
      expect(results.last['category'], 'Time-out');
      expect(results.last['locations'], [
        {'file': 'test/b_test.dart', 'line': 9, 'column': 4},
      ]);
    },
  );

  test('analyzer failures and unknown failures have no rerun target', () {
    final issue = parseFindings(
      {...row, 'mode': 'analyze'},
      'error • missing • lib/main.dart:17:8 • uri_does_not_exist',
      'demo',
    ).single;
    expect(issue['category'], 'Dependency');
    expect(issue['locations'], [
      {'file': 'lib/main.dart', 'line': 17, 'column': 8},
    ]);
    expect(issue, isNot(contains('target')));
    final fallback = parseFindings(row, 'unknown', 'demo').single;
    expect(fallback['category'], 'Cause open');
    expect(fallback, isNot(contains('target')));
  });

  test('diagnostic baseline compares the same directory, mode and target', () {
    final prior = {...row, 'id': 'old', 'status': 'passed', 'seconds': 3};
    final result = diagnoseCheck(
      [
        {...prior, 'id': 'newer'},
        row,
        {...prior, 'mode': 'analyze'},
        {...prior, 'directory': '/other'},
        {...prior, 'target': {}},
        prior,
      ],
      'sample',
      '00:01 +0 -1: /work/test/a_test.dart: Total [E]\nRenderFlex overflowed by 1 pixel\n(package:demo/unit.dart:42:4)',
      'demo',
    );
    expect(result!['baseline']['id'], 'old');
    expect(result['baseline']['delta'], 1.5);
    expect(result['findings'].single['category'], 'Layout');
    expect(result['findings'].single['locations'].single, {
      'file': 'lib/unit.dart',
      'line': 42,
      'column': 4,
    });
    expect(result['findings'].single['target'], {
      'file': 'test/a_test.dart',
      'name': 'Total',
    });
  });
  test('reject escapes, non-test files, redacted names and symbolic links', () {
    final dir = Directory.systemTemp.createTempSync('targets-');
    addTearDown(() => dir.delete(recursive: true));
    final folder = Directory('${dir.path}/test')..createSync();
    final file = File('${folder.path}/unit_test.dart')..writeAsStringSync('');
    for (final path in [
      '/test/unit_test.dart',
      'test/../test/unit_test.dart',
      'lib/main.dart',
      'test/./unit_test.dart',
      'test/name;bad.dart',
    ]) {
      expect(
        () => targetArgs(dir, {'file': path, 'name': 'hi'}),
        throwsFormatException,
      );
    }
    expect(
      () =>
          targetArgs(dir, {'file': 'test/unit_test.dart', 'name': 'token=***'}),
      throwsFormatException,
    );
    if (!Platform.isWindows) {
      Link('${folder.path}/link_test.dart').createSync(file.path);
      expect(
        () => diagnosticFile(dir, 'test/link_test.dart'),
        throwsFormatException,
      );
    }
  });
  test('no secret or version source leakage', () {
    expect(
      redactConsole('\x1b[31mBearer value\r\ntoken=hidden ghp_xxxxx'),
      'Bearer ***\ntoken=*** ***',
    );
    expect(
      versionChanges(
        '{"packages":[{"package":"abc","current":{"version":"1"},"latest":{"version":"2"},"source":"private"}]}',
      ).single,
      {
        'name': 'abc',
        'current': '1',
        'resolvable': null,
        'latest': '2',
        'direct': false,
      },
    );
    expect(
      () => versionChanges('{"packages":[{"package":"../x"}]}'),
      throwsFormatException,
    );
  });
}
