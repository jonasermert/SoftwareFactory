part of '../../factory_server.dart';

// The Flutter worker cannot start its subprocess until it reads one line from
// stdin. Assign it to an unnamed, non-inheritable kill-on-close job first.
void Function() _attachJob(Process child, String request) {
  if (!Platform.isWindows || ffi.sizeOf<ffi.IntPtr>() != 8)
    throw const CheckFailure('unsupported');
  final api = ffi.DynamicLibrary.open('kernel32.dll');
  final create = api
      .lookupFunction<
        ffi.IntPtr Function(ffi.IntPtr, ffi.IntPtr),
        int Function(int, int)
      >('CreateJobObjectW');
  final open = api
      .lookupFunction<
        ffi.IntPtr Function(ffi.Uint32, ffi.Int32, ffi.Uint32),
        int Function(int, int, int)
      >('OpenProcess');
  final assign = api
      .lookupFunction<
        ffi.Int32 Function(ffi.IntPtr, ffi.IntPtr),
        int Function(int, int)
      >('AssignProcessToJobObject');
  final set = api
      .lookupFunction<
        ffi.Int32 Function(
          ffi.IntPtr,
          ffi.Int32,
          ffi.Pointer<ffi.Uint8>,
          ffi.Uint32,
        ),
        int Function(int, int, ffi.Pointer<ffi.Uint8>, int)
      >('SetInformationJobObject');
  final close = api
      .lookupFunction<ffi.Int32 Function(ffi.IntPtr), int Function(int)>(
        'CloseHandle',
      );
  final job = create(0, 0);
  _ensure(job != 0, 'job');
  try {
    using((arena) {
      // Win64 JOBOBJECT_EXTENDED_LIMIT_INFORMATION. The first member is
      // JOBOBJECT_BASIC_LIMIT_INFORMATION with two LARGE_INTEGERs then flags.
      const extendedLimitInformation = 9, size = 144, killOnJobClose = 0x2000;
      final limits = arena<ffi.Uint8>(size);
      limits.cast<ffi.Uint32>()[4] = killOnJobClose;
      _ensure(set(job, extendedLimitInformation, limits, size) != 0, 'job');
    });
    const setQuota = 0x0100, terminate = 0x0001;
    final process = open(setQuota | terminate, 0, child.pid);
    _ensure(process != 0, 'job');
    try {
      _ensure(assign(job, process) != 0, 'job');
    } finally {
      close(process);
    }
    child.stdin.writeln(request);
    return () {
      close(job);
    };
  } catch (_) {
    close(job);
    rethrow;
  }
}

Future<int> flutterWorker() async {
  if (!Platform.isWindows) return 2;
  final line = await stdin
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .first;
  final input = jsonDecode(line) as RowData;
  final bin = p.join(Platform.environment['FLUTTER_ROOT']!, 'bin', 'cache');
  final dir = Directory(input['directory']);
  final mode = input['mode'];
  final args = switch (mode) {
    'upgrade' => _upgrade(input['package'], input['offline'] == true),
    'devices' => _listDevices,
    'integration' => _integrationArgs(input['test'], input['device']),
    'syncLock' => _syncLock,
    'install' => _install,
    'installLocked' => _installLocked,
    _ => _modes[mode] ?? _releaseTools[mode],
  };
  if (args == null || !p.isAbsolute(dir.path)) return 2;
  final target = input['target'];
  if (target != null && mode != 'test') return 2;
  final process = await Process.start(
    p.join(bin, 'dart-sdk', 'bin', 'dart.exe'),
    [
      p.join(bin, 'flutter_tools.snapshot'),
      '--suppress-analytics',
      ...args,
      if (target != null) ...targetArgs(dir, target),
    ],
    workingDirectory: dir.path,
  );
  // The worker has redirected standard handles. Windows can reject attempts
  // to inherit those handles (ERROR_INVALID_PARAMETER). Pipe both streams
  // concurrently and keep the child in the existing kill-on-close job.
  unawaited(process.stdin.close());
  final code = process.exitCode;
  await Future.wait([
    stdout.addStream(process.stdout),
    stderr.addStream(process.stderr),
  ]);
  return code;
}
