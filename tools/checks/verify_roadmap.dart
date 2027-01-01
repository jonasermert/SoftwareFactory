import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;

/// Run the registered roadmap examples on an assembled workspace. Keep the
/// report checks independent of a failure in a stateful board scenario.
Future<int> verifyRoadmap(
  Future<int> Function(String member, List<String> files) run,
) async {
  var failed = false;
  for (final (member, files) in [
    (
      'packages/factory_server',
      const [
        'test/operations/operations_contract_test.dart',
        'test/operations/extensions_test.dart',
        'test/board/orders_test.dart',
      ],
    ),
    ('extensions/factory_reports', const ['test/analysis/reports_test.dart']),
  ]) {
    try {
      if (await run(member, files) != 0) failed = true;
    } on Exception catch (error) {
      stderr.writeln('Roadmap tests failed for $member (${error.runtimeType})');
      failed = true;
    }
  }
  return failed ? 1 : 0;
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty) {
    stderr.writeln('Usage: dart run tools/checks/verify_roadmap.dart');
    exitCode = 64;
    return;
  }
  final root = File.fromUri(Platform.script).parent.parent.parent;
  final processes = LocalProcesses(
    (line, {required isError}) => (isError ? stderr : stdout).write(line),
    inherit: false,
    environment: checkoutEnvironment(Platform.environment),
  );
  exitCode = await verifyRoadmap(
    (member, files) => processes.run(
      Command('.', [
        Platform.resolvedExecutable,
        'test',
        '--reporter',
        'expanded',
        ...files,
      ]),
      Directory(p.join(root.path, member)),
      const Duration(minutes: 10),
      Cancellation(),
    ),
  );
}
