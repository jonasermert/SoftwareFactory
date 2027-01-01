part of '../../factory_server.dart';

Future<Directory> _externalLogs(Directory root, Directory output) async {
  final path = p.normalize(output.absolute.path);
  var prefix = Directory(path);
  while (!prefix.existsSync()) {
    _allowed(
      !FileSystemEntity.isLinkSync(prefix.path) &&
          prefix.parent.path != prefix.path,
    );
    prefix = prefix.parent;
  }
  final target = p.normalize(
    p.join(
      prefix.resolveSymbolicLinksSync(),
      p.relative(path, from: prefix.path),
    ),
  );
  void check(String path) => _allowed(
    !p.equals(root.path, path) && !p.isWithin(root.path, path),
    'External log directory required',
  );
  check(target);
  final dir = Directory(target);
  await _privateDirectory(dir);
  final actual = dir.resolveSymbolicLinksSync();
  check(actual);
  return Directory(actual);
}

List<String> _budget(int? cpu, int? memory) {
  if (cpu == null && memory == null) return [];
  final tool = _tool('prlimit');
  _allowed(
    Platform.isLinux &&
        tool != null &&
        cpu != null &&
        cpu >= 1 &&
        cpu <= 86400 &&
        memory != null &&
        memory >= 64 &&
        memory <= 65536,
    'Linux with prlimit and both limits required',
  );
  final size = memory! * 1024 * 1024;
  return [tool!, '--cpu=$cpu:$cpu', '--as=$size:$size', '--'];
}

Future<void> _reapGroup(Process child) async {
  final id = child.pid;
  if (Process.killPid(-id, ProcessSignal.sigterm)) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    Process.killPid(-id, ProcessSignal.sigkill);
  } else {
    // A worker might still be starting its session when cancelled.
    child.kill(ProcessSignal.sigkill);
  }
  await child.exitCode.timeout(const Duration(seconds: 5));
}

Future<List<String>> _sessionArgs(
  List<String>? command,
  List<String> budget,
) async {
  if (Platform.isLinux && File('/usr/bin/setsid').existsSync()) {
    final job =
        command ??
        [
          _tool('flutter') ?? (throw const FormatException('Missing Flutter')),
          'test',
          '--machine',
        ];
    return ['/usr/bin/setsid', ...budget, ...job];
  }
  _allowed(command == null);
  final flutter =
      _tool('flutter') ?? (throw const FormatException('Missing Flutter'));
  final source = Platform.script.path.endsWith('.dart');
  final worker = source
      ? await Isolate.resolvePackageUri(
          Uri.parse('package:factory_server/src/automation/session_worker.dart'),
        )
      : null;
  _allowed(!source || worker != null);
  return [
    ...budget,
    Platform.resolvedExecutable,
    if (source) worker!.toFilePath(),
    '--local-test-worker',
    flutter,
  ];
}

/// Run only on a trusted checkout. The command override allows an in-process
/// caller to exercise group cleanup. It is never exposed by the CLI or HTTP.
Future<RowData> localFlutterTest(
  Directory package,
  Directory output, {
  int seconds = 600,
  int? cpuSeconds,
  int? memoryMiB,
  Cancellation? stop,
  List<String>? command,
}) async {
  _allowed(Platform.isLinux || Platform.isMacOS, 'POSIX required');
  _allowed(seconds >= 1 && seconds <= 7200, 'Check time limit');
  final budget = _budget(cpuSeconds, memoryMiB);
  final root = Directory(package.resolveSymbolicLinksSync());
  final spec = File(p.join(root.path, 'pubspec.yaml'));
  _allowed(
    spec.existsSync() && !FileSystemEntity.isLinkSync(spec.path),
    'Flutter package required',
  );
  final parent = await _externalLogs(root, output);
  final run = _identifier();
  final folder = Directory(p.join(parent.path, run));
  _allowed(
    FileSystemEntity.typeSync(folder.path, followLinks: false) ==
        FileSystemEntityType.notFound,
  );
  await _privateDirectory(folder);
  final result = <String, dynamic>{
    'run': run,
    'status': 'blocked',
    'exitCode': null,
  };
  File create(String name) {
    final file = File(p.join(folder.path, name))..createSync(exclusive: true);
    _protect(file.path, 0x180);
    return file;
  }

  try {
    final args = await _sessionArgs(command, budget);
    final events = create('events.jsonl');
    final errors = create('stderr.log');
    if (stop?.cancelled == true) {
      result['status'] = 'cancelled';
      return result;
    }
    final process = await Process.start(
      args.first,
      args.skip(1).toList(),
      workingDirectory: root.path,
      environment: checkEnvironment(Platform.environment),
      includeParentEnvironment: false,
    );
    result['group'] = process.pid;
    result['status'] = 'cancelled';
    unawaited(process.stdin.close());
    // Descendants can inherit both pipe handles after the parent exits.
    // Wait for the parent first, then end its group before awaiting EOF.
    Object? pipeError;
    Future<void> record(Stream<List<int>> stream, File file) async {
      try {
        await stream.pipe(file.openWrite());
      } catch (e) {
        pipeError = e;
      }
    }

    final pipes = Future.wait([
      record(process.stdout, events),
      record(process.stderr, errors),
    ]);
    try {
      final code = await Future.any<int?>([
        process.exitCode,
        if (stop != null) stop.whenCancelled.then((_) => null),
      ]).timeout(Duration(seconds: seconds));
      if (code != null) {
        result['exitCode'] = code;
        result['status'] = code == 0 ? 'passed' : 'failed';
      }
    } on TimeoutException {
      result['status'] = 'timeout';
    } finally {
      await _reapGroup(process);
      await pipes.timeout(const Duration(seconds: 5));
      if (pipeError != null) throw pipeError!;
    }
    return result;
  } catch (_) {
    result['status'] = 'blocked';
    rethrow;
  } finally {
    create('result.json').writeAsStringSync(jsonEncode(result), flush: true);
  }
}
