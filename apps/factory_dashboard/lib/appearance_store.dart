import 'dart:io';

import 'engine_config.dart';

// Preferences follow the Windows user even when switching board folders.
File? get _settings {
  final base = Platform.environment['LOCALAPPDATA'];
  if (!Platform.isWindows || base == null || base.isEmpty) return null;
  final dir = Directory(
    '${base}/SoftwareFactory${useDartEngine ? "-Dart" : ""}',
  );
  if (FileSystemEntity.isLinkSync(dir.path)) return null;
  return File('${dir.path}/appearance-v1.txt');
}

String? read() {
  final file = _settings;
  if (file == null ||
      FileSystemEntity.isLinkSync(file.path) ||
      !file.existsSync() ||
      file.lengthSync() > 16)
    return null;
  return file.readAsStringSync().trim();
}

void write(String value) {
  final file = _settings;
  if (file == null || FileSystemEntity.isLinkSync(file.path)) return;
  file.parent.createSync(recursive: true);
  final temp = file.parent.createTempSync('appearance-');
  try {
    final next = File('${temp.path}/settings')
      ..writeAsStringSync(value, flush: true);
    next.renameSync(file.path);
  } finally {
    temp.deleteSync(recursive: true);
  }
}
