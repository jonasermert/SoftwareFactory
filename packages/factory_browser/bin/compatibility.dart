import 'dart:io';

import 'package:factory_browser/compatibility.dart';

Future<void> main(List<String> args) async {
  final root = File.fromUri(Platform.script).parent.parent.parent.parent;
  if (args.length > 1 || args.isNotEmpty && !browsers.contains(args.first)) {
    stderr.writeln('compatibility.dart [chromium|firefox|webkit]');
    exitCode = 64;
    return;
  }
  for (final browser in args.isEmpty ? browsers : args) {
    stdout.writeln('Testing $browser');
    try {
      final result = await runContracts(root, browser);
      stdout.writeln('$browser ${result.status} · ${result.reason}');
      if (result.status != 'passed') exitCode = 1;
    } catch (error, stack) {
      stderr.writeln('Browser contracts failed (${error.runtimeType})');
      stderr.writeln(stack);
      exitCode = 1;
    }
  }
}
