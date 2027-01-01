import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../dart_distribution.dart' show run;
import 'windows_stage.dart' show stageWindows;
import 'windows_release.dart' as release;

Future<String> digest(File file) async {
  if (file.lengthSync() == 0) throw StateError('Empty distribution file');
  return (await sha256.bind(file.openRead()).first).toString();
}

Future<void> publish() async {
  await run('gh', ['auth', 'status', '--hostname', 'github.com']);
  final tmp = await Directory.systemTemp.createTemp('factory-rc-');
  try {
    await run('gh', [
      'repo',
      'clone',
      release.repository,
      tmp.path,
      '--',
      '--depth',
      '1',
      '--branch',
      'main',
    ]);
    final head = await Process.run('git', [
      '-C',
      tmp.path,
      'rev-parse',
      'HEAD',
    ]);
    if (head.exitCode != 0) throw StateError('Missing commit');
    final sha = head.stdout.toString().trim();
    release.validateSource(tmp.path, sha);
    // Always invoke main's packaging entry point, including during transition.
    await run('pwsh.exe', [
      '-NoProfile',
      '-File',
      p.join(tmp.path, 'scripts', 'package-windows.ps1'),
    ], cwd: tmp.path);
    final native = Directory(p.join(tmp.path, '.factory', 'dart-windows'));
    final dir = p.join(native.path, 'release');
    await stageWindows(native, Directory(dir), sha);
    await run('gh', await release.publication(tmp.path, sha, dir, digest));
  } finally {
    await tmp.delete(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  if (!Platform.isWindows) throw UnsupportedError('Native Windows required');
  Directory.current = File.fromUri(Platform.script).parent.parent.parent;
  if (args.isNotEmpty) throw const FormatException('No arguments expected');
  await publish();
}
