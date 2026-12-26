import 'dart:io';
import 'dart:convert';

import 'package:factory_core/factory_core.dart' show decodeUniqueJson;
import 'package:factory_browser/journey.dart';

Future<void> main(List<String> args) async {
  try {
    if (args.length != 3) throw const FormatException();
    final plan = File(args.last);
    if (plan.lengthSync() > 4 * 1024 * 1024) throw const FormatException();
    final result = await runJourneys(
      Directory(args[0]),
      Directory(args[1]),
      decodeUniqueJson(plan.readAsStringSync()),
    );
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    if (!result['comparison']['matched']) exitCode = 1;
  } catch (error) {
    stderr.writeln(
      'Check trusted builds, plan and installed browsers (${error.runtimeType}).',
    );
    exitCode = 2;
  }
}
