// Assemble a portable local deployment from a verified ARM64 application build.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:factory_server/publish.dart';
import 'package:path/path.dart' as p;

import '../release/bundle_archive.dart';
import '../dart_distribution.dart' show sourceRevision;
import '../containers/docker_bundle.dart' show packageDocker;
import 'pi_config.dart' show require, regular;

String toolsRecipe(String recipe) {
  const marker = 'USER 10001:10001';
  require(marker.allMatches(recipe).length == 1, 'Unexpected Dockerfile');
  return recipe.replaceFirst(
    marker,
    r'''RUN apt-get update && apt-get install -y --no-install-recommends \
    git ca-certificates curl unzip xz-utils libglu1-mesa libstdc++6 zip \
    && rm -rf /var/lib/apt/lists/*
ENV PATH="/opt/runner/flutter/bin:${PATH}"
USER 10001:10001''',
  );
}

Future<void> main(List<String> args) async {
  if (args.length > 2 || !Platform.isLinux) {
    stderr.writeln(
      'Linux: dart run tools/pi/pi_bundle.dart [app-source [output.zip]]',
    );
    exitCode = 64;
    return;
  }
  final root = Directory.current;
  final source = Directory(
    Directory(args.firstOrNull ?? '.').resolveSymbolicLinksSync(),
  );
  final output = File(
    p.normalize(
      p.absolute(
        args.length == 2
            ? args.last
            : '.factory/SoftwareFactory-n8n-Pi-arm64.zip',
      ),
    ),
  );
  output.parent.createSync(recursive: true);
  require(
    output.path.endsWith('.zip') && !output.existsSync(),
    'Select a new ZIP path',
  );
  final temp = output.parent.createTempSync('build-pi-');
  try {
    final app = File('${temp.path}/docker.zip');
    late String revision;
    try {
      Directory.current = source;
      revision = await sourceRevision();
      require(revision.isNotEmpty, 'Expected clean app checkout');
      await packageDocker(source, app, 'arm64', commit: revision);
      require(revision == await sourceRevision(), 'Source changed');
    } finally {
      Directory.current = root;
    }
    final binary = '${temp.path}/pi';
    final build = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      '--target-arch=arm64',
      'tools/pi/pi_control.dart',
      '-o',
      binary,
    ]);
    if (build.exitCode != 0) throw StateError('${build.stdout}${build.stderr}');
    final target = File('${temp.path}/pi.zip');
    final encoder = ZipFileEncoder()..create(target.path);
    final sums = StringBuffer();
    final contents = <String, Digest>{};
    void add(String name, List<int> bytes, {bool executable = false}) {
      final path = 'pi-stack/$name';
      require(
        !name.startsWith('/') &&
            !name.contains('\\') &&
            !name.split('/').contains('..') &&
            !contents.containsKey(path),
        'Invalid path $name',
      );
      final digest = sha256.convert(bytes);
      contents[path] = digest;
      encoder.addArchiveFile(
        ArchiveFile.bytes(path, bytes)..mode = executable ? 0x1ed : 0x1a4,
      );
      if (name != 'SHA256SUMS') sums.writeln('$digest  $name');
    }

    try {
      add('pi', File(binary).readAsBytesSync(), executable: true);
      for (final name in [
        'README.md',
        'compose.yaml',
        'github.yaml',
        'flutter.yaml',
        'start.sh',
        'env.example',
      ]) {
        final content = regular('infrastructure/pi/$name').readAsStringSync();
        add(
          name,
          utf8.encode(
            content
                .replaceAll('REVISION', revision.substring(0, 12))
                .replaceAll('](../../docs/', '](softwarefactory/docs/'),
          ),
          executable: name == 'start.sh',
        );
      }
      add('.gitignore', utf8.encode('*\n'));
      for (final shot in ['automation-dashboard', 'n8n-execution']) {
        final path = 'docs/screenshots/$shot.png';
        add('softwarefactory/$path', regular(path).readAsBytesSync());
      }
      const recipe = 'softwarefactory/infrastructure/Dockerfile.dart';
      for (final entry in ZipDecoder().decodeBytes(
        app.readAsBytesSync(),
        verify: true,
      )) {
        final name = entry.name;
        if (!entry.isFile || name.startsWith('softwarefactory/compose.'))
          continue;
        require(name.startsWith('softwarefactory/'), 'Unexpected root');
        add(name, entry.content);
        if (name == recipe) {
          add(
            'softwarefactory/infrastructure/Dockerfile.tools',
            utf8.encode(toolsRecipe(utf8.decode(entry.content))),
          );
        } else if (name == '$recipe.dockerignore') {
          add(
            'softwarefactory/infrastructure/Dockerfile.tools.dockerignore',
            entry.content,
          );
        }
      }
      add('SHA256SUMS', utf8.encode(sums.toString()));
    } finally {
      await encoder.close();
    }
    await verifyBundleArchive(target, contents);
    publishNewFile(target, output);
    stdout.writeln(
      '${await sha256.bind(output.openRead()).first}  ${output.path}',
    );
  } finally {
    temp.deleteSync(recursive: true);
  }
}
