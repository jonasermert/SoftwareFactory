import 'dart:convert';
import 'dart:io';

import 'package:factory_browser/fresh_profile.dart';

Future<void> main(List<String> args) async {
  final root = Directory.current;
  if (args.isNotEmpty) {
    stderr.writeln(
      'Run from the Software Factory workspace without arguments.',
    );
    exitCode = 2;
    return;
  }
  try {
    final result = await freshProfile(
      root,
      Directory('apps/factory_dashboard/build/dart-web'),
      executable: Platform.environment['FACTORY_CHROMIUM'],
      checkAdmin: true,
    );
    stdout.writeln(jsonEncode(result));
  } catch (e, stack) {
    stderr.writeln('New browser profile check failed (${e.runtimeType})');
    stderr.writeln(stack);
    exitCode = 1;
  }
}
