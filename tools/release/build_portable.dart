import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../dart_distribution.dart' show run, sourceRevision, dashboard, server;
import '../web/web_manifest.dart';

/// Never copy a checkout, profile, build cache or symlink into an archive.
File regular(String path) {
  final file = File(path);
  if (!file.existsSync() ||
      file.resolveSymbolicLinksSync() !=
          p.canonicalize(Directory.current.path) + '/$path') {
    throw FileSystemException('Expected regular distribution file', path);
  }
  return file;
}

Future<void> stagePortablePayload(
  Directory bundle,
  Map<String, File> payload,
  String revision,
) async {
  for (final entry in payload.entries) {
    final target = File(p.join(bundle.path, entry.key));
    target.parent.createSync(recursive: true);
    await entry.value.copy(target.path);
  }
  final web = Directory(p.join(bundle.path, dashboard, 'build', 'dart-web'));
  final version = File(p.join(bundle.path, 'VERSION'))
      .readAsStringSync()
      .trim();
  final manifest = await webManifest(web, revision, version);
  await File(p.join(web.path, 'version.json'))
      .writeAsString(jsonEncode(manifest), flush: true);
  if (revision.isNotEmpty) {
    await File(p.join(bundle.path, 'factory-commit.txt'))
        .writeAsString(revision);
  }
}

Map<String, File> portablePayload(String web) {
  final payload = <String, File>{
    'THIRD_PARTY_NOTICES.md': regular('docs/THIRD_PARTY_NOTICES.md'),
  };
  for (final path in [
    'config/projects.yaml',
    'config/github_ids.json',
    'config/settings.yaml',
    'factory/factory.yaml',
    'campaigns/regression-pilot.yaml',
    'campaigns/ci-observation.json',
    'campaigns/pilot-observation.json',
    'LICENSE',
    'VERSION',
    for (final worker in Directory(
      'factory/workers',
    ).listSync(followLinks: false).whereType<Directory>())
      if (RegExp(r'^factory/workers/[a-z0-9_-]+$').hasMatch(worker.path))
        '${worker.path}/worker.md',
  ]) {
    payload[path] = regular(path);
  }
  for (final entry in Directory(
    web,
  ).listSync(recursive: true, followLinks: false)) {
    if (entry is Link) throw const FormatException('Linked web asset');
    if (entry is! File ||
        entry.path.endsWith('.map') ||
        p.basename(entry.path).startsWith('.'))
      continue;
    payload['$dashboard/build/dart-web/${p.relative(entry.path, from: web)}'] =
        entry;
  }
  return payload;
}

Future<void> main(List<String> args) async {
  if (args.length != 1 ||
      !p.isWithin(Directory('.factory').absolute.path, args.first)) {
    throw const FormatException('Use sh start.sh [--dart-engine] --rebuild');
  }
  final root = args.first;
  final revision = await sourceRevision();
  final web = '$root/web';
  await run('flutter', [
    'build',
    'web',
    '--release',
    '--output=$web',
    '--no-pub',
    '--no-web-resources-cdn',
  ], cwd: dashboard);
  for (final name in [
    'index.html',
    'main.dart.js',
    'favicon.png',
    'assets/NOTICES',
  ]) {
    if (File('$web/$name').lengthSync() == 0)
      throw const FormatException('Incomplete web build');
  }
  final payload = portablePayload(web);
  await run(Platform.resolvedExecutable, [
    'build',
    'cli',
    '-o',
    '$root/server',
  ], cwd: server);
  final dest = Directory('$root/server/bundle');
  final packagedRevision =
      revision.isNotEmpty && revision == await sourceRevision() ? revision : '';
  await stagePortablePayload(dest, payload, packagedRevision);
  await run(p.join(dest.path, 'bin', 'factory_server'), ['portable', '--help']);
}
