import 'dart:io';

import 'package:factory_browser/browser_names.dart';
import 'package:factory_browser/dart_contracts.dart';

Future<void> main(List<String> args) async {
  // The flag stays valid for existing commands. The web dashboard is the only client.
  if (args.firstOrNull == '--flutter') args = args.skip(1).toList();
  if (args.length > 1 || args.isNotEmpty && !browsers.contains(args.single)) {
    stderr.writeln('contracts.dart [--flutter] [chromium|firefox|webkit]');
    exitCode = 64;
    return;
  }
  final root = File.fromUri(Platform.script).parent.parent.parent.parent;
  for (final engine in args.isEmpty ? browsers : args) {
    try {
      final count = await runWebContracts(root, engine);
      // A count is returned only after every named event was verified.
      stdout.writeln('$engine passed · $count browser contracts');
    } on BrowserUnavailable catch (error) {
      stderr.writeln(error.reason);
      exitCode = 1;
    } on BrowserContractFailure catch (error) {
      stderr.writeln('$engine failed to verify browser contracts');
      for (final name in error.unverified) {
        stderr.writeln('Unverified · $name');
      }
      for (final place in error.places) {
        stderr.writeln('Stopped at · $place');
      }
      exitCode = 1;
    } catch (error) {
      stderr.writeln('$engine failed (${error.runtimeType})');
      exitCode = 1;
    }
  }
}
