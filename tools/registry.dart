import 'dart:convert';
import 'dart:io';

const image = 'ghcr.io/jonasermert/softwarefactory';
const architectures = ['amd64', 'arm64'];

/// Accept only the repository's revision and a release matching VERSION.
List<String> registryTags(Map<String, String> env, String version) {
  final sha = env['GITHUB_SHA'] ?? '';
  final event = env['GITHUB_EVENT_NAME'];
  final ref = env['GITHUB_REF_NAME'];
  // A manual run on the release tag publishes the version as well.
  final released =
      event == 'release' ||
      (event == 'workflow_dispatch' && env['GITHUB_REF_TYPE'] == 'tag');
  if (env['GITHUB_REPOSITORY']?.toLowerCase() !=
          'jonasermert/softwarefactory' ||
      !RegExp(r'^[a-f0-9]{40}$').hasMatch(sha)) {
    throw const FormatException('Unexpected repository or commit');
  }
  if (released) {
    if (!RegExp(r'^\d+\.\d+\.\d+(-[a-zA-Z0-9.-]+)?$').hasMatch(version) ||
        (ref != 'v$version' && ref != version)) {
      throw const FormatException('Release does not match VERSION');
    }
  } else if ((event != 'workflow_dispatch' && event != 'push') ||
      ref != 'main') {
    throw const FormatException('Expected main or a published release');
  }
  return [
    '$image:sha-$sha',
    '$image:latest',
    if (released) '$image:$version',
  ];
}

typedef Docker = Future<String> Function(List<String> args);

/// Promote the exact two locally tested images. No second build after testing.
Future<void> publish(
  Map<String, String> env,
  String version,
  Docker docker,
) async {
  final tags = registryTags(env, version);
  if (env['GITHUB_ACTIONS'] != 'true' || env['GITHUB_EVENT_NAME'] == 'push') {
    throw StateError('Publication requires manual dispatch or a release');
  }
  final ids = <String, String>{};
  for (final arch in architectures) {
    final raw = await docker(['image', 'inspect', 'factory-migration:$arch']);
    final info = (jsonDecode(raw) as List).single as Map;
    final id = info['Id'] as String;
    if (info['Os'] != 'linux' ||
        info['Architecture'] != arch ||
        info['Config']['Labels']?['org.opencontainers.image.revision'] !=
            env['GITHUB_SHA'] ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(id) ||
        ids.containsValue(id)) {
      throw StateError('Unexpected $arch image');
    }
    ids[arch] = id;
  }
  final digests = <String, String>{};
  for (final entry in ids.entries) {
    final staging = '${tags.first}-${entry.key}';
    await docker(['tag', entry.value, staging]);
    await docker(['push', staging]);
    final raw = await docker(['image', 'inspect', staging]);
    final pushed = (jsonDecode(raw) as List).single as Map;
    final digest = (pushed['RepoDigests'] as List)
        .whereType<String>()
        .where((ref) => ref.startsWith('$image@'))
        .single
        .substring(image.length + 1);
    if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest) ||
        digests.containsValue(digest)) {
      throw StateError('Missing or duplicate platform digest');
    }
    final manifest = jsonDecode(
      await docker([
        'buildx',
        'imagetools',
        'inspect',
        '$image@$digest',
        '--raw',
      ]),
    );
    final config = manifest['config']?['digest'];
    // Docker's containerd store uses the manifest digest as the image ID. The
    // older store uses the config digest. An index has no config of its own.
    if (config == null || (digest != entry.value && config != entry.value)) {
      throw StateError('Uploaded image differs from tested image');
    }
    digests[entry.key] = digest;
  }
  // Inspect the revision index before updating any moving tags.
  await docker([
    'buildx',
    'imagetools',
    'create',
    '--tag',
    tags.first,
    for (final digest in digests.values) '$image@$digest',
  ]);
  final index = jsonDecode(
    await docker(['buildx', 'imagetools', 'inspect', tags.first, '--raw']),
  );
  final entries = index['manifests'] as List;
  if (entries.length != architectures.length ||
      !architectures.every(
        (arch) => entries.any(
          (e) =>
              e['platform']['os'] == 'linux' &&
              e['platform']['architecture'] == arch &&
              e['digest'] == digests[arch],
        ),
      )) {
    throw StateError('Published manifest is incomplete or changed');
  }
  await docker([
    'buildx',
    'imagetools',
    'create',
    for (final tag in tags.skip(1)) ...['--tag', tag],
    for (final digest in digests.values) '$image@$digest',
  ]);
}

Future<void> main(List<String> args) async {
  final version = File('VERSION').readAsStringSync().trim();
  final env = Platform.environment;
  switch (args) {
    case ['check']:
      for (final tag in registryTags(env, version)) {
        stdout.writeln(tag);
      }
    case ['publish']:
      await publish(env, version, (command) async {
        final result = await Process.run('docker', command);
        if (result.exitCode != 0)
          throw ProcessException(
            'docker',
            command,
            result.stderr.toString(),
            result.exitCode,
          );
        return result.stdout.toString();
      });
    default:
      throw const FormatException('check | publish');
  }
}
