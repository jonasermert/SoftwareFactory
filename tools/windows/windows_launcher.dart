import 'dart:io';

// Publication stages the native build.
List<String> windowsCommand(List<String> args) {
  final request = args.map((a) => a.toLowerCase()).toList();
  switch (request) {
    case ['publish']:
      return ['tools/windows/windows_distribution.dart'];
    case ['build'] || ['build', '-testwindow'] || ['package']:
      return [
        'tools/dart_distribution.dart',
        'windows',
        if (request.first == 'build') ...[
          '--portable',
          if (request.length == 2) '--test-window',
        ],
      ];
    default:
      throw const FormatException('build [-TestWindow] | package | publish');
  }
}

// A clean checkout has no .dart_tool/package_config.json yet.
Future<void> main(List<String> args) async {
  if (!Platform.isWindows) throw UnsupportedError('Native Windows required');
  final target = windowsCommand(args);
  final tools = File.fromUri(Platform.script).parent;
  Directory.current = tools.parent.parent;
  final dependencies = await Process.start('flutter.bat', [
    'pub',
    'get',
    '--enforce-lockfile',
  ], mode: ProcessStartMode.inheritStdio);
  exitCode = await dependencies.exitCode;
  if (exitCode != 0) return;
  final command = await Process.start(
    Platform.resolvedExecutable,
    target,
    mode: ProcessStartMode.inheritStdio,
  );
  exitCode = await command.exitCode;
}
