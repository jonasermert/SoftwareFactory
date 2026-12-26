import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:factory_dashboard/engine_config.dart';
import 'package:factory_dashboard/desktop_host.dart';
import 'package:factory_dashboard/storage_panel.dart';
import 'package:factory_dashboard/stub.dart' as desktop;
import 'package:file_selector/file_selector.dart';

import 'desktop_start.dart';
import 'windows_shell.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  final DesktopStart start;
  try {
    start = DesktopStart.read(
      Platform.environment,
      File(Platform.resolvedExecutable).parent,
      dart: useDartEngine,
    );
  } on StartProblem catch (problem) {
    notice(problem.message);
    exit(1);
  }
  final runtime = start.runtime();
  desktop.launchLink = openGithub;
  desktop.saveFile = saveExport;
  runApp(
    DesktopHost(
      runtime: runtime,
      initialUri: desktopTaskEntry(args),
      files: DesktopFiles(
        pickReport: () async => (await openFile(
          acceptedTypeGroups: [
            const XTypeGroup(label: "JSON", extensions: ["json"]),
          ],
        ))?.path,
        pickDatabase: () async => (await openFile(
          acceptedTypeGroups: [
            const XTypeGroup(
              label: 'SQLite',
              extensions: ['sqlite3', 'sqlite', 'db'],
            ),
          ],
        ))?.path,
        pickCheckout: () => getDirectoryPath(),
        pickDirectory: start.fixed ? null : () => getDirectoryPath(),
        selectDirectory: (path) => runtime.switchFolder(path, start.preference),
      ),
    ),
  );
  runtime.start();
}
