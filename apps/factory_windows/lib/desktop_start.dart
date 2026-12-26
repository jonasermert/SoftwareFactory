import 'dart:io';

import 'package:factory_dashboard/desktop_runtime.dart';

/// Explains to the person why the app cannot open its data folder.
class StartProblem implements Exception {
  const StartProblem(this.message);
  final String message;
}

/// Everything the Windows app decides before its window opens. It has no
/// Windows calls, so it can be tested on every platform.
class DesktopStart {
  DesktopStart._(this.app, this.dart, this.state, this.preference, this.fixed);

  factory DesktopStart.read(
    Map<String, String> environment,
    Directory app, {
    required bool dart,
  }) {
    final local = environment['LOCALAPPDATA'];
    if (local == null) {
      throw const StartProblem('The Windows data folder was not found.');
    }
    final separator = Platform.pathSeparator;
    final base =
        '$local$separator${dart ? 'SoftwareFactory-Dart' : 'SoftwareFactory'}';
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
    return DesktopStart._(app, dart, state, preference, fixed != null);
  }

  final Directory app;

  /// False only for older reference bundles with the Python engine.
  final bool dart;
  final String state;
  final File preference;

  /// `FACTORY_STATE` names the folder, so the app does not offer another one.
  final bool fixed;

  File get engine {
    final separator = Platform.pathSeparator;
    return File(
      dart
          ? [app.path, 'engine', 'bin', 'factory_server.exe'].join(separator)
          : [app.path, 'engine', 'FactoryEngine.exe'].join(separator),
    );
  }

  List<String> get arguments => dart ? const ['desktop'] : const [];

  Map<String, String> environment(String folder) => {
    'FACTORY_STATE': folder,
    if (dart) 'FACTORY_ROOT': engine.parent.parent.path,
    if (!dart) 'PYTHONUTF8': '1',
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
