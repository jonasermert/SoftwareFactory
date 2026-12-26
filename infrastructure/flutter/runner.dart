// Runs Flutter for the dashboard inside a container that sees the projects
// but none of the dashboard's data. Standalone, so the image needs no packages.
//
// One connection is one command. The dashboard sends a JSON line with the
// folder and the arguments. The answer consists of frames with a kind (1
// output, 2 error output, 3 exit code), a length of four bytes and the data.
// Closing the connection stops the command.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const _commands = {'analyze', 'test', 'pub', '--version'};
const _maxRequest = 65536;

Uint8List frame(int kind, List<int> data) => Uint8List(data.length + 5)
  ..[0] = kind
  ..buffer.asByteData().setUint32(1, data.length)
  ..setAll(5, data);

/// Returns the folder and the arguments, or throws a message for the user.
({String folder, List<String> args}) parseRequest(
  String line,
  Directory projects,
) {
  final Object? data;
  try {
    data = jsonDecode(line);
  } on FormatException {
    throw const FormatException('Invalid request');
  }
  if (data is! Map || data['folder'] is! String || data['args'] is! List)
    throw const FormatException('Invalid request');
  final args = [
    for (final arg in data['args'] as List)
      if (arg is String && !arg.contains('\x00'))
        arg
      else
        throw const FormatException('Invalid request'),
  ];
  final name = args.where((arg) => arg != '--suppress-analytics').firstOrNull;
  if (!_commands.contains(name))
    throw FormatException(
      'The Flutter container does not run "flutter ${name ?? ''}".',
    );
  final String folder, root;
  try {
    root = projects.resolveSymbolicLinksSync();
    folder = Directory(data['folder']).resolveSymbolicLinksSync();
  } on FileSystemException {
    throw FormatException(
      'The Flutter container cannot read ${data['folder']}. Mount the same project folder in both containers.',
    );
  }
  if (folder != root && !folder.startsWith('$root/'))
    throw FormatException(
      'The Flutter container only runs projects in ${projects.path}.',
    );
  return (folder: folder, args: args);
}

Future<void> serve(
  Socket client,
  Directory projects, {
  List<String> flutter = const ['/usr/bin/setsid', '/usr/local/bin/flutter'],
}) async {
  int? group;
  var gone = false;
  void stop() {
    gone = true;
    // The command runs as the leader of its own group.
    if (group case final id?) Process.killPid(-id, ProcessSignal.sigkill);
  }

  // One write at a time. A slow reader slows the command down instead of
  // filling the memory.
  var sending = Future<void>.value();
  Future<void> send(int kind, List<int> data) => sending = sending.then((_) {
    if (gone) return null;
    client.add(frame(kind, data));
    return client.flush();
  });

  final request = Completer<String>();
  final input = <int>[];
  client.listen(
    (bytes) {
      if (request.isCompleted) return;
      input.addAll(bytes);
      final end = input.indexOf(10);
      if (end >= 0) {
        request.complete(
          utf8.decode(input.sublist(0, end), allowMalformed: true),
        );
      } else if (input.length > _maxRequest) {
        request.complete('');
      }
    },
    onError: (_) => stop(),
    onDone: () {
      if (!request.isCompleted) request.complete('');
      stop();
    },
  );
  unawaited(client.done.then((_) {}, onError: (_) => stop()));
  try {
    final ({String folder, List<String> args}) command;
    try {
      command = parseRequest(
        await request.future.timeout(const Duration(seconds: 10)),
        projects,
      );
    } on FormatException catch (error) {
      await send(2, utf8.encode('${error.message}\n'));
      return await send(3, [64]);
    }
    if (gone) return;
    final child = await Process.start(flutter.first, [
      ...flutter.skip(1),
      ...command.args,
    ], workingDirectory: command.folder);
    group = child.pid;
    if (gone) return stop();
    unawaited(child.stdin.close().then((_) {}, onError: (_) {}));
    Future<void> forward(Stream<List<int>> pipe, int kind) async {
      await for (final data in pipe) await send(kind, data);
    }

    final results = await Future.wait<Object?>([
      child.exitCode.then((code) {
        // Children that are still running would keep the output open.
        Process.killPid(-child.pid, ProcessSignal.sigkill);
        return code;
      }),
      forward(child.stdout, 1),
      forward(child.stderr, 2),
    ]);
    final code = results.first as int;
    await send(3, [(code < 0 ? 128 - code : code) & 0xff]);
  } on Exception catch (error) {
    if (!gone) stderr.writeln('Command failed: ${error.runtimeType}');
  } finally {
    stop();
    client.destroy();
  }
}

Future<void> main(List<String> args) async {
  final path = args.elementAtOrNull(0) ?? '/flutter/run.sock';
  final projects = Directory(args.elementAtOrNull(1) ?? '/projects');
  final file = File(path);
  if (FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound)
    file.deleteSync();
  final server = await ServerSocket.bind(
    InternetAddress(path, type: InternetAddressType.unix),
    0,
  );
  for (final signal in [ProcessSignal.sigterm, ProcessSignal.sigint])
    signal.watch().listen((_) {
      if (file.existsSync()) file.deleteSync();
      exit(0);
    });
  stdout.writeln('Flutter is ready for ${projects.path}');
  await for (final client in server) unawaited(serve(client, projects));
}
