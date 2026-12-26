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

Future<String> python() async {
  for (final name in [
    Platform.environment['FACTORY_PYTHON'] ?? 'python3.12',
    'python3',
  ]) {
    try {
      if ((await Process.run(name, ['--version'])).exitCode == 0) return name;
    } on ProcessException {
      continue;
    }
  }
  throw const FormatException('Python required for the legacy dashboard.');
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

bool selectNative(List<String> args) {
  final flags = args
      .where((value) => value == '--reference' || value == '--dart-engine')
      .toList();
  if (flags.length > 1)
    throw const FormatException('Choose a single portable engine');
  if (flags.isEmpty) return true;
  args.remove(flags.single);
  return flags.single == '--dart-engine';
}

Future<void> main(List<String> input) async {
  try {
    Directory.current = File.fromUri(Platform.script).parent.parent;
    final args = input.toList();
    final rebuild = args.remove('--rebuild');
    final native = selectNative(args);
    final only = args.remove('--build-only');
    final cache = Directory('.factory');
    if (FileSystemEntity.isLinkSync(cache.path))
      throw const FormatException('Linked cache');
    cache.createSync();
    final stamp = File(
      native ? '.factory/portable-dart-revision' : '.factory/portable-revision',
    );
    final revision = await head();
    final legacy = native ? null : await python();
    final stored =
        stamp.existsSync() && !FileSystemEntity.isLinkSync(stamp.path)
        ? stamp.readAsLinesSync()
        : <String>[];
    var name = native
        ? (stored.elementAtOrNull(1) ?? '')
        : 'SoftwareFactory.pyz';
    bool valid() =>
        !native ||
        RegExp(r'^SoftwareFactory-Dart-[a-zA-Z0-9_-]+$').hasMatch(name);
    File app() => File('.factory/$name${native ? '/bin/factory_server' : ''}');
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
          'tools/build_portable.dart',
          work.absolute.path,
          if (legacy != null) legacy,
        ]);
        if (result != 0) {
          exitCode = result;
          return;
        }
        if (native) {
          name =
              'SoftwareFactory-Dart-${work.path.split('portable-build-').last}';
          if (!valid()) throw const FormatException('Invalid bundle name');
          await Directory('${work.path}/server/bundle')
              .rename('.factory/$name');
        } else {
          await File('${work.path}/SoftwareFactory.pyz').rename(app().path);
        }
        final tmp = File('${work.path}/revision')
          ..writeAsStringSync(
            '$revision\n${native ? '$name\n' : ''}',
            flush: true,
          );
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
    exitCode = legacy == null
        ? await execute(app().absolute.path, ['portable', ...args])
        : await execute(legacy, [app().path, ...args]);
  } on Exception catch (error) {
    stderr.writeln('Start failed: $error');
    exitCode = 1;
  }
}
