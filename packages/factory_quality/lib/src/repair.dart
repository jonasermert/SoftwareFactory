part of '../factory_quality.dart';

Future<List<int>> _gitBytes(Directory root, List<String> args) async {
  final result = await Process.run('git', [
    '-C',
    root.path,
    ...args,
  ], stdoutEncoding: null);
  if (result.exitCode != 0)
    throw const FormatException('Git checkout inspection failed');
  return result.stdout as List<int>;
}

Future<Set<String>> _names(Directory root, List<String> args) async => utf8
    .decode(await _gitBytes(root, args))
    .split('\x00')
    .where((v) => v.isNotEmpty)
    .toSet();

Future<bool> singleLink(String path) async {
  final result = Platform.isWindows
      ? await Process.run('fsutil.exe', ['hardlink', 'list', path])
      : await Process.run('/usr/bin/stat', [
          if (Platform.isMacOS) ...['-f', '%l'] else ...['-c', '%h', '--'],
          path,
        ]);
  if (result.exitCode != 0) return false;
  final output = (result.stdout as String).trim();
  return Platform.isWindows
      ? output.isNotEmpty && const LineSplitter().convert(output).length == 1
      : output == '1';
}

Future<List<String>> trackedSources(Directory package) async {
  final names = await _names(package, ['ls-files', '-z', '--', 'lib', 'bin']);
  final files = <String>[];
  for (final name in names) {
    if (!name.endsWith('.dart') ||
        ['.g.dart', '.freezed.dart', '.gr.dart'].any(name.endsWith))
      continue;
    final path = p.joinAll([package.path, ...name.split('/')]);
    final file = File(path);
    if (!file.existsSync() ||
        !p.isWithin(package.path, path) ||
        !p.equals(file.resolveSymbolicLinksSync(), path) ||
        !await singleLink(path)) {
      throw FormatException('Uncertain source path: $name');
    }
    final input = file.openSync();
    try {
      if (!utf8
          .decode(input.readSync(512), allowMalformed: true)
          .contains('GENERATED CODE'))
        files.add(name);
    } finally {
      input.closeSync();
    }
  }
  return files;
}

Future<int> _repair(
  Directory package,
  Command check,
  Executor execute,
  Duration Function() remaining,
  int limit,
  List<Json> history,
  Cancellation cancellation,
) async {
  if (!const ListEquality<String>().equals(check.argv, formatCheck))
    throw const FormatException(
      'Only the fixed dart format check is repairable',
    );
  if (limit < 1 || limit > 5)
    throw const FormatException('Invalid repair limit');
  final files = await trackedSources(package);
  if (files.isEmpty) return 1;
  final seen = <Digest>{};
  while (history.length < limit) {
    remaining();
    final diff = await _gitBytes(package, [
      'diff',
      '--no-ext-diff',
      '--no-textconv',
      'HEAD',
      '--',
      ...files,
    ]);
    if (!seen.add(sha256.convert(diff))) break;
    if (!const ListEquality<String>().equals(
      files,
      await trackedSources(package),
    ))
      throw const FormatException('Repair sources changed');
    final attempt = <String, dynamic>{
      'attempt': history.length + 1,
      'files': files,
    };
    history.add(attempt);
    final code = await execute(
      Command(check.cwd, ['dart', 'format', ...files]),
      package,
      remaining(),
      cancellation,
    );
    attempt['format_exit'] = code;
    if (code != 0) return code;
    final verified = await execute(check, package, remaining(), cancellation);
    attempt['verify_exit'] = verified;
    if (verified != 1) return verified;
  }
  return 1;
}
