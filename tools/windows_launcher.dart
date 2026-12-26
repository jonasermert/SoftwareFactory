import 'dart:io';

// Publication stages the native build. Compatibility packaging is opt-in.
List<String> windowsCommand(List<String> args) {
  final request = args.map((a) => a.toLowerCase()).toList();
  final reference =
      request.remove('-reference') || request.remove('--reference');
  if (!reference && request.length == 1 && request.first == 'publish') {
    return ['tools/windows_distribution.dart', 'publish'];
  }
  switch (request) {
    case ['build'] || ['build', '-testwindow'] || ['package']:
      if (reference) return ['tools/windows_distribution.dart', ...request];
      return [
        'tools/dart_distribution.dart',
        'windows',
        if (request.first == 'build') ...[
          '--portable',
          if (request.length == 2) '--test-window',
        ],
      ];
    default:
      throw const FormatException(
        'build [-TestWindow] [-Reference] | package [-Reference] | publish',
      );
  }
}

// A clean checkout has no .dart_tool/package_config.json yet.
Future<void> main(List<String> args) async {
  if (!Platform.isWindows) throw UnsupportedError('Native Windows required');
  final target = windowsCommand(args);
  final tools = File.fromUri(Platform.script).parent;
  Directory.current = tools.parent;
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
