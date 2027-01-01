import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const containerLibraries = ['libdartaotfactory_server.so', 'libsqlite3.so'];

const containerConfiguration = {
  'LICENSE',
  'docs/THIRD_PARTY_NOTICES.md',
  'factory/factory.yaml',
  'config/projects.yaml',
  'config/settings.yaml',
  'config/github_ids.json',
  'campaigns/regression-pilot.yaml',
  'campaigns/ci-observation.json',
  'campaigns/pilot-observation.json',
};

final _worker = RegExp(r'^factory/workers/[A-Za-z0-9_-]+/worker\.md$');

bool containerResource(String path) =>
    containerConfiguration.contains(path) || _worker.hasMatch(path);

/// Hash only the runtime data copied by the Dart recipe. For an archive,
/// require an exact match to the tracked files selected for transfer.
Future<Map<String, String>> containerResources(
  Directory source, {
  Set<String>? tracked,
}) async {
  final root = source.resolveSymbolicLinksSync();
  String checked(String name, FileSystemEntityType type) {
    final path = p.joinAll([root, ...name.split('/')]);
    if (FileSystemEntity.typeSync(path, followLinks: false) != type ||
        !p.equals(File(path).resolveSymbolicLinksSync(), path)) {
      throw FormatException('Missing or linked container input $name');
    }
    return path;
  }

  final workers = Directory(
    checked('factory/workers', FileSystemEntityType.directory),
  );
  final names = {...containerConfiguration};
  for (final entry in workers.listSync(followLinks: false)) {
    if (entry is Link) throw const FormatException('Linked worker directory');
    if (entry is! Directory) continue;
    final path = 'factory/workers/${p.basename(entry.path)}/worker.md';
    if (!_worker.hasMatch(path)) {
      throw const FormatException('Unexpected worker directory');
    }
    names.add(path);
  }
  if (names.length == containerConfiguration.length ||
      tracked != null &&
          (!tracked.containsAll(names) ||
              !names.containsAll(tracked.where(containerResource)))) {
    throw const FormatException('Incomplete or untracked container resources');
  }
  final hashes = <String, String>{};
  for (final name in names) {
    final file = File(checked(name, FileSystemEntityType.file));
    hashes[name] = (await sha256.bind(file.openRead()).first).toString();
  }
  return hashes;
}

/// Check the machine type before bundling native SQLite and the server. An
/// arm64 file copied into the amd64 output directory cannot be used there.
void checkDockerLibrary(List<int> data, String arch) {
  if (!(['amd64', 'arm64'].contains(arch) &&
      data.length >= 64 &&
      data[0] == 0x7f &&
      data[1] == 69 &&
      data[2] == 76 &&
      data[3] == 70 &&
      data[4] == 2 &&
      data[5] == 1 &&
      data[6] == 1 &&
      data[16] == 3 &&
      data[17] == 0 &&
      data[18] == (arch == 'amd64' ? 62 : 183) &&
      data[19] == 0))
    throw FormatException('Expected a 64-bit Linux shared library for $arch');
}

/// Paths match the verified build stage, including the version override.
/// The manifest comes from webManifest, which validates asset paths and hashes.
String containerChecksums(
  String revision,
  String manifest,
  Map<String, String> libraries,
  Map<String, String> resources,
) {
  final assets = jsonDecode(manifest)['hashes'] as Map<String, dynamic>;
  final hashes = {
    ...resources,
    'factory-commit.txt': sha256.convert(utf8.encode(revision)),
    'apps/factory_dashboard/build/dart-web/version.json': sha256.convert(
      utf8.encode(manifest),
    ),
    for (final name in containerLibraries) 'lib/$name': libraries[name]!,
    for (final entry in assets.entries)
      'apps/factory_dashboard/build/dart-web/${entry.key}': entry.value,
  };
  final paths = hashes.keys.toList()..sort();
  return paths.map((path) => '${hashes[path]}  $path\n').join();
}

Future<String> preparedChecksums(
  Directory root,
  Directory lib,
  String arch,
  String revision,
  String manifest,
) async {
  final hashes = <String, String>{};
  for (final name in containerLibraries) {
    final file = File(p.join(lib.path, name));
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FormatException('Expected regular library $name');
    }
    final data = await file.readAsBytes();
    checkDockerLibrary(data, arch);
    hashes[name] = sha256.convert(data).toString();
  }
  return containerChecksums(
    revision,
    manifest,
    hashes,
    await containerResources(root),
  );
}
