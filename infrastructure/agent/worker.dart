// One job inside a container without projects, keys or open internet access.
// The dashboard sends a copy of the project and gets a patch or check results
// back. The process ends with the connection. Docker then starts a fresh
// container, so nothing of one job is left for the next.
//
// Both directions use frames with a kind, a length of four bytes and the data.
//   to the worker:   1 setup (JSON), 2 part of the project (tar), 3 start (text)
//   to the dashboard: 1 output, 2 end of a step (JSON), 4 part of the patch
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const _maxProject = 512 * 1024 * 1024, _maxPatch = 8 * 1024 * 1024;
const _tools = 'Bash,Edit,Glob,Grep,Read,Write';

Uint8List frame(int kind, List<int> data) => Uint8List(data.length + 5)
  ..[0] = kind
  ..buffer.asByteData().setUint32(1, data.length)
  ..setAll(5, data);

/// Splits a byte stream into frames.
Stream<(int, Uint8List)> frames(Stream<List<int>> input) async* {
  final pending = BytesBuilder(copy: false);
  int? need;
  await for (final bytes in input) {
    pending.add(bytes);
    if (pending.length < (need ?? 5)) continue;
    final data = pending.takeBytes();
    var at = 0;
    need = null;
    while (data.length - at >= 5) {
      final size = ByteData.sublistView(data, at + 1, at + 5).getUint32(0);
      if (size > _maxProject) throw const FormatException('Frame too large');
      if (data.length - at < 5 + size) {
        need = 5 + size;
        break;
      }
      yield (data[at], Uint8List.sublistView(data, at + 5, at + 5 + size));
      at += 5 + size;
    }
    pending.add(Uint8List.sublistView(data, at));
  }
}

class Worker {
  Worker(this.input, this.client, this.work, this.home);
  final Stream<List<int>> input;
  final Socket client;
  final Directory work, home;
  Directory get project => Directory('${work.path}/project');
  late Map<String, dynamic> setup;
  String _base = '';
  var _steps = 0;

  Future<void> _sending = Future.value();
  Future<void> _send(int kind, List<int> data) => _sending = _sending.then((_) {
    client.add(frame(kind, data));
    return client.flush();
  });

  Future<int> _run(
    List<String> command, {
    Directory? folder,
    String? input,
    Map<String, String>? environment,
    Duration limit = const Duration(minutes: 30),
    void Function(List<int>)? output,
  }) async {
    final child = await Process.start(
      command.first,
      command.skip(1).toList(),
      workingDirectory: (folder ?? project).path,
      environment: environment,
    );
    unawaited(child.stdin.done.then((_) {}, onError: (_) {}));
    if (input != null) child.stdin.write(input);
    unawaited(child.stdin.close().then((_) {}, onError: (_) {}));
    Future<void> forward(Stream<List<int>> pipe, {bool error = false}) async {
      await for (final data in pipe) {
        if (output != null && !error) {
          output(data);
        } else {
          await _send(1, data);
        }
      }
    }

    // A helper that keeps running must not hold the step open.
    final pipes = Future.wait([
      forward(child.stdout),
      forward(child.stderr, error: true),
    ]);
    final code = await child.exitCode.timeout(
      limit,
      onTimeout: () {
        child.kill(ProcessSignal.sigkill);
        return 124;
      },
    );
    await pipes.timeout(const Duration(seconds: 5), onTimeout: () => const []);
    return code;
  }

  Future<String> _git(List<String> args) async {
    final result = await Process.run('git', [
      '-c',
      'user.name=Agent',
      '-c',
      'user.email=agent@example.invalid',
      '-c',
      'core.hooksPath=/dev/null',
      ...args,
    ], workingDirectory: project.path);
    if (result.exitCode != 0) throw StateError('git ${args.first} failed');
    return (result.stdout as String).trim();
  }

  Future<void> _prepare(File archive) async {
    project.createSync(recursive: true);
    home.createSync(recursive: true);
    if (await _run(['tar', '-xf', archive.path]) != 0)
      throw StateError('Project copy damaged');
    archive.deleteSync();
    if (setup['mode'] != 'agent') return;
    await _git(['init', '--quiet', '--template=']);
    // Files that the project ignores but still tracks belong to it as well.
    await _git(['add', '--all', '--force']);
    await _git(['commit', '--quiet', '--allow-empty', '-m', 'Start']);
    _base = await _git(['rev-parse', 'HEAD']);
  }

  Future<void> _agent(String prompt) async {
    // A local model can take minutes until its first word.
    final local = setup['local'] == true;
    final code = await _run(
      [
        'claude',
        '--print',
        if (_steps++ > 0) '--continue',
        '--output-format',
        'stream-json',
        '--verbose',
        '--model',
        setup['model'] as String,
        '--tools',
        _tools,
        '--allowedTools',
        _tools,
        '--permission-mode',
        'dontAsk',
        '--setting-sources',
        'user',
        '--strict-mcp-config',
      ],
      input: prompt,
      environment: {
        'ANTHROPIC_API_KEY': setup['key'] as String,
        if (local) ...{
          'API_TIMEOUT_MS': '3600000',
          'API_FORCE_IDLE_TIMEOUT': '0',
        },
      },
      limit: Duration(minutes: local ? 120 : 30),
    );
    await _git(['add', '--all']);
    final patch = BytesBuilder(copy: false);
    await _run(
      [
        'git',
        'diff',
        '--cached',
        '--binary',
        '--full-index',
        '--no-color',
        '--no-ext-diff',
        '--no-textconv',
        '--no-renames',
        _base,
      ],
      output: (data) {
        if (patch.length <= _maxPatch) patch.add(data);
      },
    );
    final large = patch.length > _maxPatch;
    if (!large) await _send(4, patch.takeBytes());
    await _send(2, utf8.encode(jsonEncode({'code': code, 'large': large})));
  }

  Future<void> _check() async {
    final folder = Directory('${project.path}/${setup['directory']}');
    final locked = File('${folder.path}/pubspec.lock').existsSync();
    final results = <Map<String, dynamic>>[];
    for (final (name, args) in [
      (
        'packages',
        ['pub', 'get', '--no-example', if (locked) '--enforce-lockfile'],
      ),
      // Hints existed before the change. Only errors stop a run.
      (
        'analyze',
        ['analyze', '--no-pub', '--no-fatal-infos', '--no-fatal-warnings'],
      ),
      if (Directory('${folder.path}/test').existsSync())
        ('test', ['test', '--no-pub', '--reporter', 'expanded']),
    ]) {
      await _send(1, utf8.encode('\n> flutter ${args.join(' ')}\n'));
      final code = await _run(
        ['flutter', ...args],
        folder: folder,
        limit: const Duration(minutes: 15),
      );
      results.add({'name': name, 'code': code});
      if (code != 0) break;
    }
    await _send(2, utf8.encode(jsonEncode({'results': results})));
  }

  Future<void> serve() async {
    final archive = File('${work.path}/project.tar');
    final sink = archive.openWrite();
    var size = 0;
    var ready = false;
    await for (final (kind, data) in frames(input)) {
      switch (kind) {
        case 1:
          setup = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
        case 2 when !ready:
          size += data.length;
          if (size > _maxProject) throw StateError('Project too large');
          sink.add(data);
        case 3:
          if (!ready) {
            await sink.close();
            await _prepare(archive);
            ready = true;
          }
          setup['mode'] == 'agent'
              ? await _agent(utf8.decode(data))
              : await _check();
        default:
          throw const FormatException('Unexpected frame');
      }
    }
  }
}

Future<void> main(List<String> args) async {
  final path = args.elementAtOrNull(0) ?? '/job/run.sock';
  final work = Directory(args.elementAtOrNull(1) ?? '/work');
  if (FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound)
    File(path).deleteSync();
  final server = await ServerSocket.bind(
    InternetAddress(path, type: InternetAddressType.unix),
    0,
  );
  for (final signal in [ProcessSignal.sigterm, ProcessSignal.sigint])
    signal.watch().listen((_) => exit(0));
  stdout.writeln('Ready for one job');
  final client = await server.first;
  if (File(path).existsSync()) File(path).deleteSync();
  // The dashboard cancels a job by closing the connection.
  final input = StreamController<Uint8List>();
  client.listen(input.add, onError: (_) => exit(0), onDone: () => exit(0));
  unawaited(client.done.then((_) {}, onError: (_) => exit(0)));
  try {
    await Worker(
      input.stream,
      client,
      work,
      Directory(Platform.environment['HOME'] ?? '${work.path}/home'),
    ).serve();
  } on Object catch (error) {
    stderr.writeln('Job failed: ${error.runtimeType}');
    client.add(frame(2, utf8.encode(jsonEncode({'error': 'worker'}))));
    await client.flush().then((_) {}, onError: (_) {});
  }
  exit(0);
}
