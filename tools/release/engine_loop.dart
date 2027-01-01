import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:factory_server/engine_loop.dart';
import 'package:path/path.dart' as p;

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption(
      'cycles',
      defaultsTo: '5',
      help: 'Number of starts, 2 through 100',
    )
    ..addOption(
      'server',
      help: 'Trusted factory_server executable (desktop subcommand)',
    )
    ..addOption('engine', help: 'Trusted standalone desktop executable')
    ..addFlag('help', abbr: 'h', negatable: false);
  var step = 'argument validation';
  try {
    final options = parser.parse(args);
    if (options.flag('help')) {
      stdout.writeln(parser.usage);
      return;
    }
    final root = File.fromUri(Platform.script).parent.parent.parent;
    final server = options.option('server'), engine = options.option('engine');
    if (options.rest.isNotEmpty || (server != null && engine != null))
      throw const FormatException();
    final binary = server ?? engine;
    final command = binary == null
        ? [
            Platform.resolvedExecutable,
            'run',
            p.join(
              root.path,
              'packages',
              'factory_server',
              'bin',
              'factory_server.dart',
            ),
            'desktop',
          ]
        : [
            File(binary).resolveSymbolicLinksSync(),
            if (server != null) 'desktop',
          ];
    final report = await exerciseRestarts(
      root,
      command,
      int.parse(options.option('cycles')!),
      source: binary == null,
      onStep: (current) => step = current,
    );
    stdout.writeln(jsonEncode(report));
  } catch (error) {
    if (step == 'argument validation' && error is FormatException) {
      stderr.writeln(parser.usage);
      exitCode = 2;
      return;
    }
    stderr.writeln('Desktop check failed during $step.');
    exitCode = 1;
  }
}
