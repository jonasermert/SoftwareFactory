import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../check_quality.dart';

void main() {
  test(
    'server groups cover each nested suite once and reject empty discovery',
    () {
      final root = Directory.systemTemp.createTempSync('server-groups-');
      addTearDown(() => root.deleteSync(recursive: true));
      final tests = Directory(p.join(root.path, 'test'))..createSync();
      expect(() => serverBatches(root), throwsStateError);
      for (final file in [
        'x_test.dart',
        'nested/y_test.dart',
        'nested/support.dart',
        'a_test.dart',
      ]) {
        File(p.join(tests.path, file)).createSync(recursive: true);
      }
      expect(serverBatches(root, limit: 2), [
        [
          p.join('test', 'a_test.dart'),
          p.join('test', 'nested', 'y_test.dart'),
        ],
        [p.join('test', 'x_test.dart')],
      ]);
      if (!Platform.isWindows) {
        Link(p.join(tests.path, 'linked')).createSync(root.path);
        expect(() => serverBatches(root), throwsStateError);
      }
    },
  );

  test('every check runs on each push to main', () {
    for (final name in [
      'dart-browser',
      'dart-web-report',
      'pure-dart',
      'quality',
      'web-acceptance',
      'windows',
    ]) {
      final flow = loadYaml(
        File('.github/workflows/$name.yml').readAsStringSync(),
      );
      expect(flow['on']['push'], {
        'branches': ['main'],
      }, reason: name);
    }
  });

  test(
    'default web and quality jobs use the web dashboard and Dart checks',
    () {
      Map jobs(String name) => loadYaml(
        File('.github/workflows/$name.yml').readAsStringSync(),
      )['jobs'];
      final web = jobs('web-acceptance'), quality = jobs('quality');
      for (final config in [web, quality]) {
        expect(
          config.toString(),
          isNot(matches(RegExp(r'setup-(python|node)|\b(python|npm|pip)\b'))),
        );
      }
      expect(
        quality['dashboard']['steps'].toString(),
        allOf(
          contains('dart test'),
          contains('tools/web/build_dashboard.dart'),
        ),
      );
      expect(
        quality['evidence']['steps'].toString(),
        contains('tools/check_quality.dart'),
      );
      expect(web['browser']['strategy']['matrix']['browser'], [
        'chromium',
        'firefox',
        'webkit',
      ]);
      final steps = web['browser']['steps'].toString();
      expect(steps, contains('dart run tools/web/build_dashboard.dart'));
      expect(steps, contains(r'contracts.dart --flutter "$FACTORY_BROWSER"'));
      expect(web['container']['strategy']['matrix']['arch'], [
        'amd64',
        'arm64',
      ]);
    },
  );
}
