import 'dart:io';

import 'package:args/args.dart';
import 'package:factory_browser/factory_browser.dart';

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption('ready', mandatory: true)
    ..addOption('baseline')
    ..addOption(
      'baseline-sha256',
      help: 'Trusted digest of the original report.json',
    )
    ..addOption(
      'browser',
      allowed: ['chromium', 'firefox', 'webkit'],
      defaultsTo: 'chromium',
    )
    ..addOption('executable');
  try {
    final options = parser.parse(args);
    if (options.rest.length != 2)
      throw const FormatException('Expected BUILD and NEW_REPORT');
    final base = options.option('baseline');
    final report = await browserProbe(
      Directory(options.rest.first),
      Directory(options.rest.last),
      options.option('ready')!,
      baseline: base == null ? null : Directory(base),
      baselineSha256: options.option('baseline-sha256'),
      browser: options.option('browser')!,
      executable: options.option('executable'),
    );
    if (visualFailure(report)) exitCode = 1;
  } on FormatException catch (e) {
    stderr.writeln(
      '${e.message}\ndart run packages/factory_browser/bin/probe.dart BUILD NEW_REPORT --ready SELECTOR\n${parser.usage}',
    );
    exitCode = 2;
  } catch (e) {
    stderr.writeln(
      'Browser probe failed (${e.runtimeType}). Check local browser, build, selector and output paths.',
    );
    exitCode = 2;
  }
}
