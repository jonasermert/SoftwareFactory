import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'src/unique_json.dart';

const requiredDashboardAssets = {
  'index.html',
  'main.dart.js',
  'styles.css',
  'favicon.png',
  'fonts/Geist.ttf',
  'fonts/GeistMono.ttf',
  'fonts/OFL.txt',
  'NOTICES',
};

bool validWebAsset(String name) =>
    name
        .split('/')
        .every(
          (part) => RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.-]*$').hasMatch(part),
        ) &&
    !name.startsWith('api/') &&
    name != 'version.json';

Future<Map<String, dynamic>> webManifest(
  Directory root,
  String revision,
  String version,
) async {
  if (FileSystemEntity.typeSync(root.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw const FormatException(
      'Expected a regular dashboard output directory',
    );
  }
  final files = <String, File>{};
  for (final entry in root.listSync(followLinks: false, recursive: true)) {
    if (entry is Directory) continue;
    final path = p.split(p.relative(entry.path, from: root.path)).join('/');
    if (entry is! File)
      throw FormatException('Unexpected link in dashboard output');
    if (path == 'version.json') continue;
    if (!validWebAsset(path) || entry.lengthSync() == 0)
      throw FormatException('Invalid web asset $path');
    files[path] = entry;
  }
  if (!files.keys.toSet().containsAll(requiredDashboardAssets))
    throw const FormatException('Incomplete dashboard build');
  final metadata = decodeUniqueJson(
    File(p.join(root.path, 'version.json')).readAsStringSync(),
  );
  if (metadata is! Map<String, dynamic> ||
      metadata['version'] != version ||
      metadata['package_name'] != 'factory_dashboard') {
    throw const FormatException('Dashboard version mismatch');
  }
  final hashes = {
    for (final path in files.keys.toList()..sort())
      path: (await sha256.bind(files[path]!.openRead()).first).toString(),
  };
  // A fresh build has neither field. Never turn evidence from an
  // earlier acceptance run into a new build by overwriting its provenance.
  if (metadata.containsKey('commit') || metadata.containsKey('hashes')) {
    final recorded = metadata['hashes'];
    if (metadata['commit'] != revision ||
        recorded is! Map<String, dynamic> ||
        recorded.length != hashes.length ||
        hashes.entries.any((e) => recorded[e.key] != e.value)) {
      throw const FormatException('Rebuild stale dashboard output');
    }
  }
  return {...metadata, 'commit': revision, 'hashes': hashes};
}
