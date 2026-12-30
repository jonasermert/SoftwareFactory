import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';

import 'package:factory_core/factory_core.dart' show decodeUniqueJson;
import 'package:factory_core/platform_evidence.dart';

import 'dart_distribution.dart'
    show sourceRevision, container, prepareContainer, run;
import 'web_smoke.dart';

void _require(bool ok, String step) {
  if (!ok) throw StateError('Container check failed at $step');
}

Future<String> _docker(List<String> args, {String? input}) async {
  final child = await Process.start('docker', args);
  final output = child.stdout.transform(utf8.decoder).join();
  final errors = child.stderr.drain<void>();
  try {
    if (input != null) child.stdin.writeln(input);
    await child.stdin.close();
    final code = await child.exitCode.timeout(const Duration(minutes: 2));
    await errors;
    final value = await output;
    _require(code == 0, 'docker ${args.first}');
    return value.trim();
  } finally {
    child.kill();
  }
}

String _secret(int count) {
  final random = Random.secure();
  return base64Url
      .encode(List.generate(count, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

/// A random name that Docker accepts for containers, volumes and images.
/// Base64url can contain runs such as "-_", which image names do not allow.
String probeName() {
  final random = Random.secure();
  final id = List.generate(
    18,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  return 'factory-probe-$id';
}

void checkArchitecture(
  String target,
  String mode,
  ffi.Abi host,
  String daemon, {
  String? model,
}) {
  _require(
    ['web-amd64', 'pi-arm64'].contains(target) &&
        ['hardware', 'vm', 'emulated'].contains(mode),
    'target and mode',
  );
  if (mode == 'emulated') return;
  if (target == 'web-amd64') {
    _require(
      host == ffi.Abi.linuxX64 && ['amd64', 'x86_64'].contains(daemon),
      'amd64 host',
    );
  } else {
    _require(
      host == ffi.Abi.linuxArm64 &&
          ['arm64', 'aarch64'].contains(daemon) &&
          mode == 'hardware' &&
          model?.startsWith('Raspberry Pi') == true,
      'Raspberry Pi hardware',
    );
  }
}

/// Check a loaded Linux image on the ARM runner. This runner is not a Pi.
/// Keep the checks local and never emit a platform acceptance report.
Future<void> checkArmTransfer(
  String manifest, {
  required Map<String, String> environment,
  required ffi.Abi host,
  int port = 8765,
  Future<String> Function(List<String> args, {String? input}) docker = _docker,
}) async {
  final commit = environment['GITHUB_SHA'] ?? '';
  _require(
    host == ffi.Abi.linuxArm64 &&
        !environment.containsKey('DOCKER_HOST') &&
        RegExp(r'^[0-9a-f]{40}$').hasMatch(commit),
    'ARM transfer host or revision',
  );
  final metadata = decodeUniqueJson(manifest);
  _require(
    metadata is Map &&
        metadata['commit'] == commit &&
        metadata['package_name'] == 'factory_dashboard' &&
        metadata['version'] is String &&
        metadata['version'].isNotEmpty &&
        metadata['hashes'] is Map,
    'ARM transfer manifest',
  );
  _require(
    await docker(['context', 'show']) == 'default' &&
        [
          'aarch64',
          'arm64',
        ].contains(await docker(['info', '--format', '{{.Architecture}}'])),
    'local ARM daemon',
  );
  final image = await docker([
    'image',
    'inspect',
    '--format',
    '{{.Os}}/{{.Architecture}} {{.Id}}',
    'factory-migration:arm64',
  ]);
  _require(
    RegExp(r'^linux/arm64 sha256:[0-9a-f]{64}$').hasMatch(image),
    'loaded ARM image',
  );
  // Use the immutable ID for setup and both starts, even if the tag moves.
  await _exerciseImage(
    arch: 'arm64',
    commit: commit,
    version: (metadata as Map)['version'],
    build: () async => manifest,
    localImage: image.split(' ').last,
    port: port,
    docker: docker,
    measure: (step, run) async {
      await run();
      stdout.writeln('arm64 $step passed');
    },
  );
}

Future<void> exerciseContainer(
  PlatformEvidence evidence, {
  required Future<String> Function() build,
  String? localImage,
  int port = 8765,
  Future<String> Function(List<String> args, {String? input}) docker = _docker,
}) => _exerciseImage(
  arch: evidence.target.split('-').last,
  commit: evidence.commit,
  version: evidence.version,
  build: build,
  localImage: localImage,
  port: port,
  docker: docker,
  measure: evidence.measure,
);

Future<void> _exerciseImage({
  required String arch,
  required String commit,
  required String version,
  required Future<String> Function() build,
  required String? localImage,
  required int port,
  required Future<String> Function(List<String> args, {String? input}) docker,
  required Future<void> Function(String, Future<void> Function()) measure,
}) async {
  final name = probeName();
  final image = localImage ?? 'factory-migration:$arch';
  final password = _secret(32), title = _secret(16);
  final flags = [
    '--platform',
    'linux/$arch',
    '--read-only',
    '--cap-drop',
    'ALL',
    '--security-opt',
    'no-new-privileges:true',
    '--env',
    'FACTORY_LOCAL_SIGN_IN=1',
    '-v',
    '$name:/data',
  ];
  String? id;
  String? winner;
  late final String manifest;
  var volume = false;
  Future<void> start() async {
    id = await docker([
      'create',
      '--name',
      name,
      ...flags,
      '-p',
      '127.0.0.1:$port:8765',
      image,
    ]);
    // Retain the container ID even if startup fails, so cleanup can remove it.
    await docker(['start', id!]);
    final machine = await docker(['exec', id!, 'uname', '-m']);
    _require(
      arch == 'amd64'
          ? machine == 'x86_64'
          : ['aarch64', 'arm64'].contains(machine),
      'container architecture',
    );
  }

  try {
    for (final first in [true, false]) {
      final client = WebProbe(port);
      try {
        await measure(first ? 'container' : 'restart', () async {
          if (first) {
            manifest = await build();
            _require(
              await docker(['volume', 'create', name]) == name,
              'volume',
            );
            volume = true;
            // Bootstrap with the packaged private pipe, never environment
            // variables or argv. No listener is exposed during account creation.
            final setup = await docker(
              [
                'run',
                '--rm',
                '-i',
                '--network',
                'none',
                ...flags,
                image,
                'desktop',
              ],
              input: jsonEncode({
                'path': 'setup',
                'body': jsonEncode({'name': 'admin', 'password': password}),
              }),
            );
            _require(jsonDecode(setup)['status'] == 200, 'private bootstrap');
          } else {
            await docker(['stop', id!]);
            await docker(['rm', id!]);
            id = null;
          }
          await start();
          await client.ready(commit, version, expectedManifest: manifest);
        });
        await measure(
          first ? 'login' : 'relogin',
          () => client.login(password),
        );
        await measure(first ? 'status' : 'statusAfter', () async {
          final anonymous = WebProbe(port);
          try {
            await anonymous.smoke(flutter: true, expectedManifest: manifest);
          } finally {
            anonymous.close();
          }
        });
        await measure(first ? 'board' : 'persisted', () async {
          winner = await client.board(title, create: first, previous: winner);
        });
      } finally {
        client.close();
      }
    }
  } finally {
    try {
      if (id != null) await docker(['rm', '-f', id!]);
    } finally {
      if (volume) await docker(['volume', 'rm', name]);
    }
  }
}

Future<void> main(List<String> args) async {
  final isolated = args.length == 4 && args.last == '--isolated';
  if ((!isolated && args.length != 3) || args[1] != '--mode')
    throw const FormatException(
      'web-amd64|pi-arm64 --mode hardware|vm|emulated [--isolated]',
    );
  final target = args.first, mode = args[2];
  _require(
    Platform.isLinux &&
        !Platform.environment.containsKey('DOCKER_HOST') &&
        await _docker(['context', 'show']) == 'default',
    'local Docker context',
  );
  final commit = await sourceRevision();
  _require(commit.isNotEmpty, 'clean revision');
  final daemon = await _docker(['info', '--format', '{{.Architecture}}']);
  checkArchitecture(
    target,
    mode,
    ffi.Abi.current(),
    daemon,
    model: mode == 'hardware' && target == 'pi-arm64'
        ? latin1.decode(await File('/proc/device-tree/model').readAsBytes())
        : null,
  );
  final version = File('VERSION').readAsStringSync().trim();
  final runtime = (await _docker([
    'version',
    '--format',
    '{{.Server.Version}}',
  ])).split('-').first;
  final evidence = PlatformEvidence(
    target: target,
    mode: mode,
    commit: commit,
    version: version,
    runtime: runtime,
  );
  final image = isolated ? probeName() : null;
  var built = false;
  try {
    await exerciseContainer(
      evidence,
      localImage: image,
      build: () async {
        final arch = target.split('-').last;
        final String manifest;
        if (image == null) {
          manifest = await container(arch);
        } else {
          manifest = await prepareContainer(arch);
          await run('docker', [
            'buildx',
            'build',
            '--load',
            '--platform',
            'linux/$arch',
            '-t',
            image,
            '-f',
            'infrastructure/Dockerfile.dart',
            '.',
          ]);
          built = true;
        }
        _require(commit == await sourceRevision(), 'unchanged revision');
        return manifest;
      },
    );
  } finally {
    try {
      if (built && image != null) await _docker(['image', 'rm', image]);
    } finally {
      await evidence.save(Directory('.factory/dart-platform'));
    }
  }
}
