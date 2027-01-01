// Build and verify a local Flutter candidate. No release, tag or remote update.
import 'dart:io';

import 'package:args/args.dart';
import 'package:factory_server/factory_server.dart' show buildLocalCandidate;
import 'package:path/path.dart' as p;

import '../dart_distribution.dart' show run, dashboard, server;
import '../host.dart';

Future<void> pack(Directory output, {bool offline = false}) async {
  final root = Directory.current.resolveSymbolicLinksSync();
  const cli = 'packages/factory_cli';
  final flutter = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final dart = Platform.resolvedExecutable;
  await buildLocalCandidate(
    Directory(root),
    output,
    binaryName: 'factory-${hostSystem.toLowerCase()}-$hostArchitecture',
    platform:
        '$hostSystem-${Platform.operatingSystemVersion}-$hostArchitecture',
    build: (temp, binary, version) async {
      await run(flutter, [
        'pub',
        'get',
        '--enforce-lockfile',
        if (offline) '--offline',
      ]);
      for (final pkg in [cli, dashboard]) {
        await run(dart, [
          'format',
          '--output=none',
          '--set-exit-if-changed',
          'lib',
          'test',
          if (pkg == cli) 'bin',
        ], cwd: pkg);
        await run(dart, ['analyze'], cwd: pkg);
      }
      await run(dart, [
        'compile',
        'exe',
        'bin/factory.dart',
        '-o',
        binary.path,
      ], cwd: cli);
      final env = {
        'FACTORY_ROOT': root,
        'FACTORY_BINARY': binary.path,
        'FACTORY_DART_SELF_CHECK': '1',
      };
      final result = await Process.run(binary.path, [
        '--version',
      ], environment: env);
      if (result.exitCode != 0 || result.stdout.toString().trim() != version) {
        throw const FormatException('CLI version deviates');
      }
      final engine = p.join(temp.path, 'engine');
      await run(dart, ['build', 'cli', '-o', engine], cwd: server);
      env['FACTORY_DART_BINARY'] = p.join(
        engine,
        'bundle',
        'bin',
        Platform.isWindows ? 'factory_server.exe' : 'factory_server',
      );
      await run(dart, ['run', '$cli/test/smoke.dart'], env: env);
      await run(
        flutter,
        ['test', '--no-pub', '-r', 'expanded'],
        cwd: dashboard,
        env: env,
      );
      await run(flutter, [
        'build',
        'web',
        '--release',
        '--no-pub',
        '--no-web-resources-cdn',
        '--output=${p.join(temp.path, 'build', 'web')}',
      ], cwd: dashboard);
    },
  );
}

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption(
      'out',
      mandatory: true,
      help: 'New directory outside the checkout',
    )
    ..addFlag('offline', negatable: false, help: 'Use the local Pub cache')
    ..addFlag('help', abbr: 'h', negatable: false);
  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln(parser.usage);
    return;
  }
  try {
    final options = parser.parse(args);
    final path = options.option('out')!;
    if (path.trim().isEmpty || options.rest.isNotEmpty)
      throw FormatException(parser.usage);
    await pack(Directory(path), offline: options.flag('offline'));
  } on Exception catch (error) {
    stderr.writeln('No candidate created. $error');
    exitCode = 1;
  }
}
