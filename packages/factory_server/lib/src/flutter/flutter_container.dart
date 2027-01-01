part of '../../factory_server.dart';

String _mountPath(FileSystemEntity entry) {
  final path = entry.resolveSymbolicLinksSync();
  _allowed(!RegExp('[,\r\n"]').hasMatch(path), 'Invalid bind mount');
  return path;
}

RowData flutterContainerPlan(
  Directory project,
  String image,
  File worker, {
  int cores = 2,
  int memory = 2048,
  int seconds = 600,
}) {
  _allowed(
    RegExp(r'^[a-z0-9][a-z0-9./:_-]*@sha256:[0-9a-f]{64}$').hasMatch(image),
    'Image with full SHA-256 required',
  );
  _allowed(
    cores >= 1 &&
        cores <= 16 &&
        memory >= 512 &&
        memory <= 32768 &&
        seconds >= 1 &&
        seconds <= 7200,
    'Check resource limits',
  );
  final root = _mountPath(project);
  final spec = File(p.join(root, 'pubspec.yaml'));
  _allowed(
    p.dirname(root) != root &&
        spec.existsSync() &&
        !FileSystemEntity.isLinkSync(spec.path),
    'Check the Flutter folder',
  );
  _allowed(
    worker.existsSync() && !FileSystemEntity.isLinkSync(worker.path),
    'Check the container worker',
  );
  final script = _mountPath(worker);
  final name = 'factory-${_identifier()}';
  final args = [
    'docker',
    'run',
    '--rm',
    '--name',
    name,
    '--pull=never',
    '--network=none',
    '--read-only',
    '--cap-drop=ALL',
    '--security-opt=no-new-privileges',
    '--pids-limit=256',
    '--cpus',
    '$cores',
    '--memory',
    '${memory}m',
    '--memory-swap',
    '${memory}m',
    '--user',
    '1000:1000',
    '--env',
    'HOME=/tmp',
    '--env',
    'DART_SUPPRESS_ANALYTICS=true',
    '--env',
    'FLUTTER_SUPPRESS_ANALYTICS=true',
    '--tmpfs',
    '/tmp:rw,nosuid,nodev,size=256m,mode=1777',
    '--tmpfs',
    '/work:rw,nosuid,nodev,size=${memory ~/ 2}m,uid=1000,gid=1000',
    '--mount',
    'type=bind,src=$root,dst=/source,readonly',
    '--mount',
    'type=bind,src=$script,dst=/factory-worker.dart,readonly',
    '--entrypoint',
    'dart',
    image,
    '/factory-worker.dart',
  ];
  return {'name': name, 'argv': args, 'seconds': seconds};
}

typedef ContainerCommand = Future<int> Function(
  List<String> args,
  int seconds,
  Cancellation stop,
  BytesBuilder? capture,
);

Future<int> _dockerCommand(
  List<String> args,
  int seconds,
  Cancellation stop,
  BytesBuilder? capture,
) async {
  final docker = _tool(Platform.isWindows ? 'docker.exe' : 'docker');
  _allowed(docker != null && args.first == 'docker', 'Docker required');
  return LocalProcesses(
    (_, {required isError}) {},
    environment: checkEnvironment(Platform.environment),
    inherit: false,
    onBytes: (data, {required isError}) {
      if (capture != null) {
        if (!isError && capture.length <= 1048576) capture.add(data);
      } else {
        (isError ? stderr : stdout).add(data);
      }
    },
  ).run(
    Command('.', [docker!, ...args.skip(1)]),
    Directory.current,
    Duration(seconds: seconds),
    stop,
  );
}

Future<int> runFlutterContainer(
  Directory project,
  String image,
  File worker, {
  int cores = 2,
  int memory = 2048,
  int seconds = 600,
  Cancellation? stop,
  ContainerCommand invoke = _dockerCommand,
}) async {
  final job = flutterContainerPlan(
    project,
    image,
    worker,
    cores: cores,
    memory: memory,
    seconds: seconds,
  );
  final token = stop ?? Cancellation();
  // Docker may only warn when the daemon cannot enforce these controls.
  final info = BytesBuilder();
  _allowed(
    await invoke(
              ['docker', 'info', '--format', '{{json .}}'],
              30,
              token,
              info,
            ) ==
            0 &&
        info.length <= 1048576,
    'Check local Docker server',
  );
  final data = jsonDecode(utf8.decode(info.takeBytes()));
  _allowed(
    data['OSType'] == 'linux' &&
        [
          'MemoryLimit',
          'SwapLimit',
          'CpuCfsPeriod',
          'CpuCfsQuota',
          'PidsLimit',
        ].every((key) => data[key] == true),
    'Docker cannot enforce CPU, memory, swap and PID limits',
  );
  if (token.cancelled) throw const Cancelled();
  var finished = false;
  try {
    final code = await invoke(job['argv'], seconds, token, null);
    finished = true;
    return code;
  } finally {
    if (!finished) {
      _allowed(
        await invoke(
              ['docker', 'rm', '--force', job['name']],
              30,
              Cancellation(),
              null,
            ) ==
            0,
        'Check interrupted container ${job['name']}',
      );
    }
  }
}
