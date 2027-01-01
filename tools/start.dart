// Intentionally SDK-only. A cached build does not need Pub or Flutter.
import 'dart:async';
import 'dart:io';

Future<int> execute(String name, List<String> args) async {
  final child = await Process.start(
    name,
    args,
    mode: ProcessStartMode.inheritStdio,
  );
  // The terminal sends Ctrl+C to the entire foreground group. Give the
  // child time to finish its shutdown before forwarding a parent-only signal.
  Timer? interrupt;
  final signals = [
    for (final signal in [ProcessSignal.sigterm, ProcessSignal.sigint])
      signal.watch().listen((_) {
        if (signal == ProcessSignal.sigint && stdin.hasTerminal) {
          interrupt ??= Timer(
            const Duration(seconds: 2),
            () => child.kill(signal),
          );
        } else {
          child.kill(signal);
        }
      }),
  ];
  try {
    return await child.exitCode;
  } finally {
    interrupt?.cancel();
    for (final stream in signals) {
      await stream.cancel();
    }
  }
}

Future<String> head() async {
  try {
    final result = await Process.run('git', ['rev-parse', '--verify', 'HEAD']);
    final hash = result.stdout.toString().trim();
    if (result.exitCode == 0 && RegExp(r'^[0-9a-f]{40}$').hasMatch(hash))
      return hash;
  } on ProcessException {
    return '';
  }
  return '';
}

/// Dart is the only engine. The flag stays valid for existing start commands.
void acceptEngineFlag(List<String> args) {
  if (args.contains('--reference'))
    throw const FormatException(
      'The Python engine was removed after 2.0.0. Start without --reference',
    );
  args.remove('--dart-engine');
  if (args.contains('--dart-engine'))
    throw const FormatException('Repeated --dart-engine');
}

Future<void> main(List<String> input) async {
  try {
    Directory.current = File.fromUri(Platform.script).parent.parent;
    final args = input.toList();
    final rebuild = args.remove('--rebuild');
    acceptEngineFlag(args);
    final only = args.remove('--build-only');
    final cache = Directory('.factory');
    if (FileSystemEntity.isLinkSync(cache.path))
      throw const FormatException('Linked cache');
    cache.createSync();
    final stamp = File('.factory/portable-dart-revision');
    final revision = await head();
    final stored =
        stamp.existsSync() && !FileSystemEntity.isLinkSync(stamp.path)
        ? stamp.readAsLinesSync()
        : <String>[];
    var name = stored.elementAtOrNull(1) ?? '';
    bool valid() =>
        RegExp(r'^SoftwareFactory-Dart-[a-zA-Z0-9_-]+$').hasMatch(name);
    File app() => File('.factory/$name/bin/factory_server');
    if (FileSystemEntity.isLinkSync(stamp.path))
      throw const FormatException('Linked revision');
    if (rebuild ||
        revision.isEmpty ||
        stored.firstOrNull != revision ||
        !valid() ||
        !app().existsSync() ||
        app().lengthSync() == 0) {
      final work = await cache.createTemp('portable-build-');
      try {
        final command = ['pub', 'get', '--enforce-lockfile'];
        if (await execute('flutter', [...command, '--offline']) != 0 &&
            await execute('flutter', command) != 0) {
          throw const FormatException('Flutter workspace unavailable');
        }
        final result = await execute(Platform.resolvedExecutable, [
          'tools/release/build_portable.dart',
          work.absolute.path,
        ]);
        if (result != 0) {
          exitCode = result;
          return;
        }
        name =
            'SoftwareFactory-Dart-${work.path.split('portable-build-').last}';
        if (!valid()) throw const FormatException('Invalid bundle name');
        await Directory('${work.path}/server/bundle').rename('.factory/$name');
        final tmp = File('${work.path}/revision')
          ..writeAsStringSync('$revision\n$name\n', flush: true);
        await tmp.rename(stamp.path);
        stdout.writeln(
          'Package for other computers: ${cache.absolute.path}/$name',
        );
      } finally {
        await work.delete(recursive: true);
      }
    }
    if (only) return;
    if (app().resolveSymbolicLinksSync() != app().absolute.path)
      throw const FormatException('Linked launcher');
    exitCode = await execute(app().absolute.path, ['portable', ...args]);
  } on Exception catch (error) {
    stderr.writeln('Start failed: $error');
    exitCode = 1;
  }
}
