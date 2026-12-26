// Run from the workspace with the compiled operator and the native server
// bundle. Neither path is resolved from the ambient executable search path.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart' show equals;

Future<void> main(List<String> args) async {
  if (args.length != 2)
    throw const FormatException('Expected CLI and server paths');
  final executable = File(args[0]).resolveSymbolicLinksSync();
  final server = File(args[1]).resolveSymbolicLinksSync();
  final root = Directory.current;
  final temp = await Directory.systemTemp.createTemp('review command cases ');
  final file = File(p.join(temp.path, 'evidence file.json'));
  final commands = <String>{};
  var count = 0, rejected = 0;
  try {
    Future<void> check(
      String name,
      dynamic request,
      dynamic expected, {
      bool reject = false,
    }) async {
      final command = name.replaceAll('_', '-');
      commands.add(command);
      await file.writeAsString(jsonEncode(request));
      final result = await Process.run(
        executable,
        [command, p.basename(file.path)],
        workingDirectory: temp.path,
        environment: {
          'FACTORY_ROOT': root.path,
          'FACTORY_LOCAL_SIGN_IN': '1',
          'FACTORY_STATE': p.join(temp.path, 'private-state'),
          'FACTORY_DART_BINARY': server,
          'FACTORY_PYTHON': p.join(temp.path, 'missing-python'),
        },
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (reject) {
        if (result.exitCode != 2 ||
            result.stdout != '' ||
            result.stderr.toString().contains('private-test-text')) {
          throw StateError(
            'Expected sanitized rejection from $command at case $count',
          );
        }
        rejected++;
      } else if (result.exitCode != 0 ||
          !equals(expected).matches(jsonDecode(result.stdout), {})) {
        throw StateError(
          'Report mismatch for $command at case $count with exit ${result.exitCode}',
        );
      }
      count++;
    }

    for (final kind in [
      'api',
      'journey',
      'flutter',
      'operations_review',
      'test_review',
      'review_regression',
    ]) {
      final raw = await File(
        p.join(
          root.path,
          'extensions',
          'factory_reports',
          'test',
          '${kind}_cases.json',
        ),
      ).readAsString();
      final cases = jsonDecode(raw);
      if (cases is Map) {
        for (final e in cases.entries) {
          await check(e.key, e.value['request'], e.value['expected']);
        }
      } else {
        for (final row in cases) {
          await check(
            row['name'],
            row['input'],
            row['expected'],
            reject: row['reject'] == true,
          );
        }
      }
    }
    if (commands.length != 19 || count != 107 || rejected != 12)
      throw StateError('Incomplete CLI contract set');
    for (final command in commands.toList()) {
      await check(command, {'private-test-text': true}, null, reject: true);
    }
    stdout.writeln(
      '$count compiled CLI calls passed across ${commands.length} commands including $rejected rejections.',
    );
  } finally {
    await temp.delete(recursive: true);
  }
}
