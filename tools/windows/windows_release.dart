// This entry point also runs in a sparse, dependency-free release checkout.
import 'dart:io';

const repository = 'jonasermert/softwarefactory';
const version = '2.0.0-rc.11';
const tag = 'windows-v$version';
const installer = 'SoftwareFactory-Setup-x64.exe';
const portable = 'SoftwareFactory-Windows-x64.zip';
const sums = 'SHA256SUMS.txt';

void validateSource(String root, String sha) {
  if (!RegExp(r'^[a-f0-9]{40}$').hasMatch(sha) ||
      !File('$root/docs/releases/$tag.md').existsSync() ||
      !File('$root/apps/factory_windows/pubspec.yaml')
          .readAsLinesSync()
          .contains('version: $version')) {
    throw StateError('Expected Windows RC 11 on main');
  }
}

Future<List<String>> publication(
  String root,
  String sha,
  String dir,
  Future<String> Function(File) hash,
) async {
  validateSource(root, sha);
  File artifact(String name) {
    final path = '$dir/$name';
    if (FileSystemEntity.typeSync(path, followLinks: false) !=
            FileSystemEntityType.file ||
        File(path).lengthSync() == 0) {
      throw StateError('Missing or invalid $name');
    }
    return File(path);
  }

  final expected = StringBuffer();
  for (final name in [installer, portable]) {
    final digest = await hash(artifact(name));
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest))
      throw StateError('Invalid SHA-256');
    expected.writeln('$digest  $name');
  }
  if (artifact(sums).readAsStringSync() != expected.toString()) {
    throw StateError('Invalid SHA256SUMS.txt');
  }
  return [
    'release',
    'create',
    tag,
    '--repo',
    repository,
    '--target',
    sha,
    '--prerelease',
    '--latest=false',
    '--title',
    'Software Factory for Windows · $version',
    '--notes-file',
    '$root/docs/releases/$tag.md',
    for (final name in [installer, portable, sums]) '$dir/$name',
  ];
}

Future<void> main(List<String> args) async {
  final env = Platform.environment;
  if (!Platform.isLinux ||
      args.length != 1 ||
      args.single != 'publish-hosted' ||
      env['GITHUB_ACTIONS'] != 'true' ||
      env['GITHUB_REF'] != 'refs/heads/main' ||
      env['GITHUB_REPOSITORY']?.toLowerCase() != repository) {
    throw StateError(
      'Only the Windows publication workflow on main is supported',
    );
  }
  final command = await publication('.', env['GITHUB_SHA']!, 'dist', (
    file,
  ) async {
    final result = await Process.run('sha256sum', ['--', file.path]);
    if (result.exitCode != 0) throw StateError('SHA-256 failed');
    return result.stdout.toString().split(' ').first;
  });
  final process = await Process.start(
    'gh',
    command,
    mode: ProcessStartMode.inheritStdio,
  );
  exitCode = await process.exitCode;
}
