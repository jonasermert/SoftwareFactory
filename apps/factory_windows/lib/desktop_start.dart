import 'dart:io';

import 'package:factory_windows/dashboard/platform/desktop_runtime.dart';

/// Explains to the person why the app cannot open its data folder.
class StartProblem implements Exception {
  const StartProblem(this.message);
  final String message;
}

/// Everything the Windows app decides before its window opens. It has no
/// Windows calls, so it can be tested on every platform.
class DesktopStart {
  DesktopStart._(this.app, this.state, this.preference, this.fixed);

  factory DesktopStart.read(Map<String, String> environment, Directory app) {
    final local = environment['LOCALAPPDATA'];
    if (local == null) {
      throw const StartProblem('The Windows data folder was not found.');
    }
    final separator = Platform.pathSeparator;
    final base = '$local${separator}SoftwareFactory-Dart';
    final preference = File('$base${separator}selected-folder.txt');
    final fixed = environment['FACTORY_STATE'];
    var state = fixed ?? base;
    if (fixed == null && preference.existsSync()) {
      try {
        state = preference.readAsStringSync().trim();
        if (state.isEmpty || !Directory(state).existsSync()) {
          throw const FormatException();
        }
      } catch (_) {
        throw StartProblem(
          'The selected data folder is not available. Check the drive or rename ${preference.path} to reset your selection.',
        );
      }
    }
    return DesktopStart._(app, state, preference, fixed != null);
  }

  final Directory app;

  final String state;
  final File preference;

  /// `FACTORY_STATE` names the folder, so the app does not offer another one.
  final bool fixed;

  File get engine {
    final separator = Platform.pathSeparator;
    return File(
      [app.path, 'engine', 'bin', 'factory_server.exe'].join(separator),
    );
  }

  List<String> get arguments => const ['desktop'];

  Map<String, String> environment(String folder) => {
    'FACTORY_STATE': folder,
    'FACTORY_ROOT': engine.parent.parent.path,
  };

  DesktopRuntime runtime() => DesktopRuntime(
    (folder) => Process.start(
      engine.path,
      arguments,
      workingDirectory: engine.parent.path,
      environment: environment(folder),
    ),
    state,
  );
}
