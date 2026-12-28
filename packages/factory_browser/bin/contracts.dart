import 'dart:convert';
import 'dart:io';

import 'package:factory_browser/browser_names.dart';
import 'package:factory_browser/dart_contracts.dart';

Future<void> main(List<String> args) async {
  final reference = args.firstOrNull == '--reference';
  final flutter = args.firstOrNull == '--flutter';
  if (reference || flutter) args = args.skip(1).toList();
  String? grep;
  if (args.length >= 2 && args.first == '--grep') {
    grep = args[1];
    args = args.skip(2).toList();
  }
  if (flutter && grep != null ||
      args.length > 1 ||
      args.isNotEmpty && !browsers.contains(args.single)) {
    stderr.writeln(
      'contracts.dart [--flutter | [--reference] [--grep PATTERN]] [chromium|firefox|webkit]',
    );
    exitCode = 64;
    return;
  }
  final root = File.fromUri(Platform.script).parent.parent.parent.parent;
  final target = reference
      ? Platform.environment['PLAYWRIGHT_JSON_OUTPUT_FILE']
      : null;
  if (target != null && (args.length != 1 || grep != null)) {
    exitCode = 64;
    return;
  }
  Future<void> record(Map<String, dynamic> data) async {
    if (target == null) return;
    final output = File(target);
    await output.create(exclusive: true);
    await output.writeAsString(jsonEncode(data), flush: true);
  }

  for (final engine in args.isEmpty ? browsers : args) {
    try {
      final count = flutter
          ? await runFlutterContracts(root, engine)
          : await runDartContracts(
              root,
              engine,
              reference: reference,
              grep: grep,
            );
      // A count is returned only after every named event was verified.
      await record({
        'stats': {'expected': count, 'unexpected': 0, 'flaky': 0, 'skipped': 0},
      });
      stdout.writeln('$engine passed · $count browser contracts');
    } on BrowserUnavailable catch (error) {
      await record({'error': error.reason});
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
