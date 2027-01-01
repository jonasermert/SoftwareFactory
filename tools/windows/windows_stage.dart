import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../dart_distribution.dart' show build, sourceRevision;
import 'windows_archive.dart';
import 'windows_release.dart' as rc;

const nativeZip = 'SoftwareFactory-Dart-Windows-x64.zip';
const nativeInstaller = 'SoftwareFactory-Dart-Setup-x64.exe';

/// Keep the public filenames consumed by the updater. Never mix candidate
/// artifacts with a previous run or the compatibility builder's output.
Future<void> stageWindows(
  Directory source,
  Directory output,
  String revision,
) async {
  if (!RegExp(r'^[0-9a-f]{40}$').hasMatch(revision) ||
      FileSystemEntity.typeSync(output.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
    throw StateError('Expected a clean revision and fresh release directory');
  }
  File artifact(String name) {
    final path = p.join(source.path, name);
    if (FileSystemEntity.typeSync(path, followLinks: false) !=
            FileSystemEntityType.file ||
        File(path).lengthSync() == 0)
      throw StateError('Expected a regular $name');
    return File(path);
  }

  final temp = output.parent.createTempSync('stage-');
  try {
    final hashes = <String, String>{};
    for (final pair in [
      (nativeZip, rc.portable),
      (nativeInstaller, rc.installer),
    ]) {
      final copy = await artifact(pair.$1).copy(p.join(temp.path, pair.$2));
      hashes[pair.$1] = (await sha256.bind(copy.openRead()).first).toString();
    }
    final original = hashes.entries.map((e) => '${e.value}  ${e.key}\n').join();
    if (artifact(rc.sums).readAsStringSync() != original) {
      throw StateError('Native artifacts changed after packaging');
    }
    await verifyWindowsArchive(File(p.join(temp.path, rc.portable)), revision);
    await File(p.join(temp.path, rc.sums)).writeAsString(
      '${hashes[nativeInstaller]}  ${rc.installer}\n${hashes[nativeZip]}  ${rc.portable}\n',
    );
    await temp.rename(output.path);
  } finally {
    if (temp.existsSync()) await temp.delete(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  if (!Platform.isWindows || args.isNotEmpty)
    throw UnsupportedError('Run without arguments on Windows');
  final revision = await sourceRevision();
  rc.validateSource('.', revision);
  final expected = Platform.environment['GITHUB_SHA'];
  if (expected != null && expected != revision)
    throw StateError('Checkout changed');
  await stageWindows(build, Directory(p.join(build.path, 'release')), revision);
}
