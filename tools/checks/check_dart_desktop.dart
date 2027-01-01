import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;

/// Build the selected checkout's native assets in an exclusive folder. Never
/// pick up a global engine or run an operator's preconfigured desktop profile.
Future<void> main(List<String> args) async {
  final full = args.length == 1 && args.single == '--full';
  if (!full && args.isNotEmpty)
    throw const FormatException('Expected [--full]');
  final root = File.fromUri(Platform.script).parent.parent.parent;
  final temp = await Directory.systemTemp.createTemp('desktop-self-check-');
  final destination = p.join(temp.path, 'server');
  final binary = p.join(
    destination,
    'bundle',
    'bin',
    Platform.isWindows ? 'factory_server.exe' : 'factory_server',
  );
  Future<int> run(
    String member,
    String exe,
    List<String> args, {
    bool desktop = false,
  }) async {
    final proc = await Process.start(
      exe,
      args,
      workingDirectory: p.join(root.path, member),
      includeParentEnvironment: false,
      environment: {
        ...checkoutEnvironment(Platform.environment),
        'FACTORY_DART_SELF_CHECK': '1',
        if (desktop) 'FACTORY_DART_BINARY': binary,
      },
      mode: ProcessStartMode.inheritStdio,
    );
    return proc.exitCode;
  }

  try {
    exitCode = await run(
      'packages/factory_server',
      Platform.resolvedExecutable,
      ['build', 'cli', '-o', destination],
    );
    if (exitCode != 0) return;
    if (!File(binary).existsSync())
      throw const FileSystemException('Missing native engine');
    exitCode = await run(
      'packages/factory_server',
      Platform.resolvedExecutable,
      [
        'test',
        '-j',
        '1',
        'test/desktop/desktop_pipe_test.dart',
        'test/board/board_test.dart',
      ],
      desktop: true,
    );
    if (exitCode != 0) return;
    if (full) {
      exitCode = await run('.', Platform.resolvedExecutable, [
        'run',
        'tools/checks/check_flutter_engine.dart',
        binary,
        '--full',
      ]);
      if (exitCode != 0) return;
    }
    exitCode = await run(
      'apps/factory_dashboard',
      Platform.isWindows ? 'flutter.bat' : 'flutter',
      ['test', '--no-pub'],
      desktop: true,
    );
  } finally {
    await temp.delete(recursive: true);
  }
}
