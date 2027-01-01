import 'dart:io';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';
import '../../../tools/checks/mac_check.dart' show applePlan;

void main() {
  test('Apple runner only builds the selected debug target after tests', () {
    const prefix = [
      ['xcodebuild', '-version'],
      ['flutter', '--version'],
      ['flutter', 'pub', 'get'],
      ['flutter', 'analyze'],
      ['flutter', 'test'],
    ];
    expect(applePlan('ios'), [
      ...prefix,
      ['flutter', 'build', 'ios', '--simulator', '--debug'],
    ]);
    expect(applePlan('macos'), [
      ...prefix,
      ['flutter', 'build', 'macos', '--debug'],
    ]);
    expect(() => applePlan('ios --release'), throwsFormatException);
  });

  test('label launcher creates the configured alias just once', () async {
    final folder = Directory.systemTemp.createTempSync('labels offline ');
    addTearDown(() => folder.delete(recursive: true));
    final gh = File('${folder.path}/gh')..writeAsStringSync(r'''#!/bin/sh
case "$2" in
  list) cat "$STATE" ;;
  create) echo "$3" >> "$STATE" ;;
  *) exit 1 ;;
esac
''');
    expect((await Process.run('chmod', ['755', gh.path])).exitCode, 0);
    final state = File('${folder.path}/labels')
      ..writeAsStringSync('factory-ready\n');
    final config = loadYaml(
      File('../../factory/factory.yaml').readAsStringSync(),
    );
    final script = File('../../scripts/setup-labels.sh').absolute;
    for (var i = 0; i < 2; i++) {
      final result = await Process.run(
        'sh',
        [script.path],
        workingDirectory: folder.path,
        environment: {
          'STATE': state.path,
          'PATH': '${folder.path}:${Platform.environment['PATH']}',
          'FACTORY_ROOT': Directory('../..').absolute.path,
        },
      );
      expect(result.exitCode, 0, reason: result.stderr.toString());
    }
    expect(state.readAsLinesSync(), [
      'factory-ready',
      'factory:${config['alias']}',
    ]);
  }, skip: Platform.isWindows ? 'POSIX compatibility entry point' : false);
}
