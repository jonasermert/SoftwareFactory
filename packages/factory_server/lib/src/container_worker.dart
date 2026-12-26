// Mounted read-only into a networkless Linux container. Keep this entry
// point standalone so the runner never needs to download a Dart dependency.
import 'dart:io';

Future<void> _copy(Directory source, Directory work) async {
  await for (final entry in source.list(followLinks: false)) {
    final path = '${work.path}/${entry.path.split('/').last}';
    if (entry is Directory) {
      final next = await Directory(path).create();
      await _copy(entry, next);
    } else if (entry is Link) {
      // cp -R preserves link text and never traverses a linked directory.
      await Link(path).create(await entry.target());
    } else if (entry is File &&
        await FileSystemEntity.type(entry.path, followLinks: false) ==
            FileSystemEntityType.file) {
      await entry.copy(path);
    } else {
      throw const FileSystemException('Unexpected file type');
    }
  }
}

typedef FlutterJob = Future<int> Function(Directory, List<String>);
Future<int> _flutter(Directory work, List<String> args) async {
  final child = await Process.start(
    'flutter',
    args,
    workingDirectory: work.path,
    mode: ProcessStartMode.inheritStdio,
  );
  return child.exitCode;
}

Future<int> checkCopy(
  Directory source,
  Directory work, {
  FlutterJob invoke = _flutter,
}) async {
  if (!await work.list().isEmpty ||
      !File('${source.path}/pubspec.yaml').existsSync())
    throw const FormatException('Check mounts');
  await _copy(source, work);
  final deps = await invoke(work, ['pub', 'get', '--offline']);
  if (deps != 0) return deps;
  return invoke(work, ['test', '--no-pub', '--machine']);
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty || !Platform.isLinux)
    throw const FormatException('Check container');
  exitCode = await checkCopy(Directory('/source'), Directory('/work'));
}
