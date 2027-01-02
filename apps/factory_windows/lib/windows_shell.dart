import 'dart:io';

import 'package:factory_windows/dashboard/platform/desktop_engine.dart';
import 'package:factory_dashboard/platform/export_name.dart';
import 'package:ffi/ffi.dart';
import 'package:file_selector/file_selector.dart';
import 'package:win32/win32.dart';

void notice(String message) => using((arena) {
  MessageBox(
    null,
    arena.pcwstr(message),
    arena.pcwstr('Software Factory'),
    MB_OK | MB_ICONERROR,
  );
});

void openGithub(String url) {
  if (!allowedGithubLink(url)) {
    notice('This GitHub link is not allowed.');
    return;
  }
  final code = using(
    (arena) => ShellExecute(
      null,
      arena.pcwstr('open'),
      arena.pcwstr(url),
      null,
      null,
      SW_SHOWNORMAL,
    ).address,
  );
  if (code <= 32) notice('The browser could not be opened.');
}

Future<void> saveExport(String format, String content) async {
  final name = exportName(format);
  if (name == null) return;
  final extension = name.split('.').last;
  try {
    final target = await getSaveLocation(
      suggestedName: name,
      acceptedTypeGroups: [
        XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
      ],
    );
    if (target != null)
      await File(target.path).writeAsString(content, flush: true);
  } catch (_) {
    notice('File could not be saved. Please check the location.');
  }
}
