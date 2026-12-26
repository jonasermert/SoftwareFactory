import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import 'dart_distribution.dart' show run, sourceRevision, dashboard, server;
import 'web_manifest.dart';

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

Future<Directory?> yamlLocation(String executable) async {
  final result = await Process.run(executable, ['-m', 'pip', 'show', 'PyYAML']);
  if (result.exitCode != 0) return null;
  final fields = <String, String>{};
  for (final line in result.stdout.toString().split('\n')) {
    final split = line.indexOf(':');
    if (split > 0)
      fields[line.substring(0, split)] = line.substring(split + 1).trim();
  }
  if (fields['Version'] != '6.0.3' || !fields.containsKey('Location'))
    return null;
  return Directory(fields['Location']!);
}

Future<void> legacy(
  String work,
  String python,
  Map<String, File> payload,
) async {
  var site = await yamlLocation(python);
  if (site == null) {
    final venv = '$work/venv';
    await run(python, ['-m', 'venv', venv]);
    final builder = '$venv/bin/python';
    await run(builder, ['-m', 'pip', 'install', '-r', 'requirements-dev.txt']);
    site = await yamlLocation(builder);
  }
  if (site == null) throw const FormatException('PyYAML 6.0.3 required');
  final encoder = ZipFileEncoder()
    ..create('$work/SoftwareFactory.pyz', level: 6);
  try {
    await encoder.addFile(
      regular('infrastructure/portable/start.py'),
      '__main__.py',
    );
    encoder.addArchiveFile(ArchiveFile.string('scripts/__init__.py', ''));
    // Include lazy imports and extension providers, but no untracked files.
    List<String> names;
    if (FileSystemEntity.typeSync('.git') == FileSystemEntityType.notFound) {
      final inventory = jsonDecode(
        regular('docs/pure-dart-inventory.json').readAsStringSync(),
      );
      names = [
        for (final entry in inventory['files'])
          if (entry['path'].startsWith('scripts/') &&
              entry['path'].endsWith('.py') &&
              File(entry['path']).existsSync())
            entry['path'] as String,
      ];
    } else {
      final sources = await Process.run('git', [
        'ls-files',
        '-z',
        '--',
        'scripts/*.py',
      ]);
      if (sources.exitCode != 0)
        throw const FormatException('Cannot identify legacy modules');
      names = sources.stdout.toString().split('\x00')
        ..removeWhere((s) => s.isEmpty);
    }
    if (!names.contains('scripts/dashboard.py'))
      throw const FormatException('Missing legacy dashboard');
    for (final path in names) {
      if (!RegExp(r'^scripts/(?:\w+/)*\w+\.py$').hasMatch(path))
        throw FormatException('Invalid source path $path');
      if (path != 'scripts/__init__.py')
        await encoder.addFile(regular(path), path);
    }
    for (final entry in payload.entries) {
      await encoder.addFile(
        entry.value,
        entry.key.replaceFirst(
          '$dashboard/build/dart-web/',
          '$dashboard/build/web/',
        ),
      );
    }
    for (final file in Directory(
      '${site.path}/yaml',
    ).listSync(followLinks: false).whereType<File>()) {
      if (file.path.endsWith('.py'))
        await encoder.addFile(file, 'yaml/${p.basename(file.path)}');
    }
    await encoder.addFile(
      File('${site.path}/pyyaml-6.0.3.dist-info/licenses/LICENSE'),
      'PyYAML-LICENSE',
    );
  } finally {
    await encoder.close();
  }
  await run(python, ['$work/SoftwareFactory.pyz', '--help']);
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
  final payload = <String, File>{};
  for (final path in [
    'config/projects.yaml',
    'config/github_ids.json',
    'config/settings.yaml',
    'factory/factory.yaml',
    'campaigns/regression-pilot.yaml',
    'campaigns/ci-observation.json',
    'campaigns/pilot-observation.json',
    'LICENSE',
    'THIRD_PARTY_NOTICES.md',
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
  if (args.isEmpty ||
      args.length > 2 ||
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
  if (args.length == 2) return legacy(root, args.last, payload);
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
