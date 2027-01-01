import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';

List<List<String>> applePlan(String target) {
  if (!['macos', 'ios'].contains(target))
    throw const FormatException('Unknown Apple platform');
  return [
    ['xcodebuild', '-version'],
    ['flutter', '--version'],
    ['flutter', 'pub', 'get'],
    ['flutter', 'analyze'],
    ['flutter', 'test'],
    ['flutter', 'build', target, if (target == 'ios') '--simulator', '--debug'],
  ];
}

Future<void> main(List<String> args) async {
  if (!Platform.isMacOS) {
    stderr.writeln('macOS required');
    exitCode = 2;
    return;
  }
  if (args.length != 3) {
    stderr.writeln('mac-check.sh KEY CHECKOUT ios|macos');
    exitCode = 2;
    return;
  }
  try {
    final [key, path, target] = args;
    final commands = applePlan(target);
    final root = File.fromUri(Platform.script).parent.parent.parent;
    final profile = parseProjectRegistry(
      File('${root.path}/config/projects.yaml').readAsStringSync(),
    )[key];
    if (profile == null) throw const FormatException('Unknown project');
    final checkout = Directory(Directory(path).resolveSymbolicLinksSync());
    stdout.writeln(
      const JsonEncoder.withIndent('  ')
          .convert(await identifyCheckout(checkout, profile)),
    );
    if (!Directory('${checkout.path}/$target').existsSync())
      throw const FormatException('Platform missing in the project');
    if ((await checkoutGit(checkout, ['status', '--porcelain'])).isNotEmpty)
      throw const FormatException('Dirty checkout');
    for (final command in commands) {
      final proc = await Process.start(
        command.first,
        command.skip(1).toList(),
        workingDirectory: checkout.path,
        mode: ProcessStartMode.inheritStdio,
      );
      exitCode = await proc.exitCode;
      if (exitCode != 0) return;
    }
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exitCode = 2;
  }
}
