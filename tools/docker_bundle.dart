// Produce a Compose build context with a prebuilt browser client. No Flutter
// SDK, local application profile or repository checkout is needed
// on the recipient’s machine. Docker still pulls platform base images.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart' show requiredWebFiles;
import 'package:factory_server/publish.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'bundle_archive.dart';
import 'container_inputs.dart';
import 'dart_distribution.dart' show sourceRevision;
import 'web_manifest.dart';

export 'container_inputs.dart' show checkDockerLibrary;

void _require(bool check, String message) {
  if (!check) throw FormatException(message);
}

const _prefix = 'softwarefactory/';
const _web = 'apps/factory_dashboard/build/';
// Only reviewed templates belong in a portable build. Operator exports may
// include private endpoints, pinned data or credential references.
const _automation = {
  'compose.n8n.yaml',
  'compose.n8n-cloud.yaml',
  'compose.ollama.yaml',
  'compose.flutter.yaml',
  'infrastructure/flutter/Dockerfile',
  'infrastructure/flutter/Dockerfile.dockerignore',
  'infrastructure/flutter/runner.dart',
  'compose.agent.yaml',
  'infrastructure/agent/Dockerfile',
  'infrastructure/agent/Dockerfile.dockerignore',
  'infrastructure/agent/gateway.dart',
  'infrastructure/agent/worker.dart',
  'docs/agent-runs.md',
  'docs/n8n.md',
  'docs/n8n-cloud.md',
  'docs/n8n-local-model.md',
  'infrastructure/n8n/examples/issue-drafts.json',
  'infrastructure/n8n/cloud/factory-cloud.json',
  'infrastructure/n8n/workflows/factory-health.json',
  'infrastructure/n8n/workflows/factory-issues.json',
  'infrastructure/n8n/workflows/factory-pulls.json',
  'infrastructure/n8n/workflows/factory-quality.json',
  'infrastructure/n8n/workflows/factory-dependencies.json',
  'infrastructure/n8n/workflows/factory-release.json',
  'infrastructure/n8n/workflows/factory-agents.json',
  'infrastructure/n8n/workflows/factory-notifications.json',
};
const _fixed = {
  'VERSION',
  'LICENSE',
  'THIRD_PARTY_NOTICES.md',
  'infrastructure/README.md',
  'docs/project-overview.md',
  'docs/windows.md',
  'docs/previews/web-overview.png',
  'factory/factory.yaml',
  'config/projects.yaml',
  'config/settings.yaml',
  'campaigns/regression-pilot.yaml',
};

bool bundledSource(String name, {required bool reference}) =>
    _fixed.contains(name) ||
    (!reference && _automation.contains(name)) ||
    RegExp(r'^docs/previews/windows-[A-Za-z0-9_-]+\.png$').hasMatch(name) ||
    RegExp(r'^factory/workers/[A-Za-z0-9_-]+/worker\.md$').hasMatch(name) ||
    (reference
        ? name == 'requirements-dev.txt' ||
              RegExp(
                r'^scripts/(?:(?:extensions(?:/lab)?|acceptance)/)?[A-Za-z0-9_-]+\.py$',
              ).hasMatch(name) ||
              RegExp(r'^(config|campaigns)/[A-Za-z0-9_-]+\.yaml$')
                  .hasMatch(name)
        : containerResource(name));

// Distribution templates are reviewed inputs, not operator overrides. Pin
// the whole document, including the overlay copied verbatim into the ZIP.
// A few selected YAML keys cannot rule out other services, mounts or commands.
const _reviewedCompose = {
  'compose.dart.yaml':
      '0e3563eeecf76596294ff0a25b319675d047f9ed4d99d608e4c0ae31b4c4aec2',
  'compose.reference.yaml':
      '296b07a758434036a7d2d2a011fc6a5a023f88e88ef87ab05c7d44677808cf0c',
  'compose.n8n.yaml':
      '73b7b3833af415b70ce7658951846eac4a3cf21d6de4b9ca16a873f5c6067328',
  'compose.n8n-cloud.yaml':
      'b20fb0477fb139696be6c9f284e4e3ec9d1ab938da92b00dbb02c851538df06f',
  'compose.ollama.yaml':
      '3a9dd104a5453581acfddff0f8dcaba20c99c4bdf7dfda28c91f16bac3d90fef',
  'infrastructure/n8n/examples/issue-drafts.json':
      '6ffcc29002cbbdabf36dac77c9cbcc7c7ba8120036b4d564547ed56100c08816',
  'compose.flutter.yaml':
      'ef79b13fbbad4cb51021efb89c655d1e5285ff4c740e5b1e1ef60ed6ef2cc41a',
  'compose.agent.yaml':
      '7281e08b7d618514d6cb5a7b71c0c3ae6200d36ef9d482571575f8a9f7db2c46',
  'infrastructure/n8n/cloud/factory-cloud.json':
      'f4c2268f3dde0ca3cb9786a8b1b26eaf89a2eb1d3334721062985e55ab0e0cf2',
};

void _verifyTemplate(String name, String source) {
  final digest = sha256.convert(utf8.encode(source.replaceAll('\r\n', '\n')));
  _require(
    digest.toString() == _reviewedCompose[name],
    'Unreviewed template: $name. Check the diff before updating its SHA-256.',
  );
}

Map<String, dynamic> bundleCompose(String source, String target) {
  _verifyTemplate(
    target == 'reference' ? 'compose.reference.yaml' : 'compose.dart.yaml',
    source,
  );
  final compose =
      jsonDecode(jsonEncode(loadYaml(source))) as Map<String, dynamic>;
  final service = compose['services']['dashboard'] as Map;
  _require(
    service['read_only'] == true &&
        service['ports'].single == '127.0.0.1:8765:8765' &&
        service['cap_drop'].single == 'ALL' &&
        service['security_opt'].single == 'no-new-privileges:true',
    'Unsafe dashboard configuration',
  );
  if (target == 'reference') {
    _require(
      service['build']['dockerfile'] == 'infrastructure/Dockerfile',
      'Wrong reference build',
    );
    service['build']['args'] = {'WEB_SOURCE': 'bundled'};
  } else {
    _require(['amd64', 'arm64'].contains(target), 'Invalid architecture');
    service['platform'] = 'linux/$target';
    service['image'] = 'factory-migration:$target';
    service['build'] = {
      'context': '.',
      'dockerfile': 'infrastructure/Dockerfile.dart',
    };
  }
  return compose;
}

void _checkWorkflow(String name, List<int> bytes) {
  final workflow = jsonDecode(utf8.decode(bytes));
  final job = p.basenameWithoutExtension(name).substring('factory-'.length);
  final path = job == 'health' ? 'health' : 'n8n/$job';
  final error = 'Unexpected n8n export in $name';
  _require(
    workflow is Map &&
        workflow['active'] == false &&
        workflow['pinData'] == null &&
        workflow['credentials'] == null &&
        workflow['nodes'] is List &&
        workflow['nodes'].length == 3,
    error,
  );
  final nodes = workflow['nodes'] as List;
  const types = ['manualTrigger', 'scheduleTrigger', 'httpRequest'];
  for (final (i, node) in nodes.indexed) {
    _require(
      node is Map &&
          node['credentials'] == null &&
          node['type'] == 'n8n-nodes-base.${types[i]}',
      error,
    );
  }
  final params = nodes.last['parameters'];
  final options = params is Map ? params['options'] : null;
  if (options
      case {
        'timeout': int t,
        'redirect': {'redirect': {'followRedirects': false}},
      }
      when t > 0) {
    _require(options.length == 2, error);
  } else {
    throw FormatException(error);
  }
  _require(
    params is Map &&
        params['url'] == 'http://dashboard:8765/api/$path' &&
        params.keys.every(
          const {
            'method',
            'url',
            'options',
            'authentication',
            'genericAuthType',
          }.contains,
        ) &&
        (job == 'health'
            ? params['method'] == null && params['authentication'] == null
            : params['method'] == 'POST' &&
                  params['authentication'] == 'genericCredentialType' &&
                  params['genericAuthType'] == 'httpHeaderAuth'),
    error,
  );
}

class _Tree {
  _Tree(this.root);
  final Directory root;

  File file(String name) {
    _require(
      p.posix.isRelative(name) &&
          p.posix.normalize(name) == name &&
          !name.contains('\\') &&
          !name.contains(':') &&
          !name.split('/').contains('..'),
      'Unsafe path',
    );
    final f = File(p.joinAll([root.path, ...name.split('/')]));
    _require(
      FileSystemEntity.typeSync(f.path, followLinks: false) ==
              FileSystemEntityType.file &&
          p.equals(f.resolveSymbolicLinksSync(), f.path),
      'Missing or linked file $name',
    );
    return f;
  }

  String get version {
    final value = file('VERSION').readAsStringSync().trim();
    _require(
      RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][A-Za-z0-9.+-]+)?$')
          .hasMatch(value),
      'Invalid version',
    );
    return value;
  }

  Future<Set<String>> sources(bool reference) async {
    final tracked = await Process.run('git', [
      'ls-files',
      '-z',
      '--cached',
    ], workingDirectory: root.path);
    _require(
      tracked.exitCode == 0,
      'A Git checkout is required to exclude untracked content',
    );
    final paths = (tracked.stdout as String)
        .split('\x00')
        .where((n) => bundledSource(n, reference: reference))
        .toSet();
    _require(
      paths.containsAll(_fixed) &&
          paths.any((n) => n.startsWith('factory/workers/')) &&
          (reference
              ? paths.containsAll({
                  'scripts/docker_start.py',
                  'scripts/dashboard.py',
                  'requirements-dev.txt',
                })
              : paths.containsAll({..._automation, ...containerConfiguration})),
      'Incomplete distribution inputs',
    );
    return paths;
  }
}

Future<void> packageDocker(
  Directory directory,
  File destination,
  String target, {
  required String commit,
}) async {
  final reference = target == 'reference';
  final tree = _Tree(Directory(directory.resolveSymbolicLinksSync()));
  final version = tree.version;
  final compose = bundleCompose(
    tree
        .file(reference ? 'compose.reference.yaml' : 'compose.dart.yaml')
        .readAsStringSync(),
    target,
  );
  final recipe = 'infrastructure/Dockerfile${reference ? '' : '.dart'}';
  final files = await tree.sources(reference)
    ..addAll([recipe, '$recipe.dockerignore']);
  final hashes = <String, String>{};
  final web = '$_web${reference ? 'web' : 'dart-web'}';
  final metadata = tree.file('$web/version.json');
  final metadataBytes = metadata.readAsBytesSync();
  if (reference) {
    final info = jsonDecode(utf8.decode(metadataBytes));
    _require(info['version'] == version, 'Dashboard version mismatch');
    final entries = Map<String, String>.from(info['hashes']);
    _require(
      {...entries.keys, 'version.json'}.containsAll(requiredWebFiles),
      'Incomplete reference dashboard',
    );
    for (final entry in entries.entries) {
      _require(
        validWebAsset(entry.key) && !entry.key.endsWith('.map'),
        'Unexpected browser file',
      );
      hashes['$web/${entry.key}'] = entry.value;
    }
  } else {
    final folder = '.factory/server-$target';
    final stamp = '$folder/factory-commit.txt';
    final manifest = '$folder/web-version.json';
    _require(
      RegExp(r'^[a-f0-9]{40}$').hasMatch(commit) &&
          tree.file(stamp).readAsStringSync() == commit,
      'Rebuild the server from this clean revision',
    );
    final expected = await webManifest(metadata.parent, commit, version);
    final content = tree.file(manifest).readAsBytesSync();
    _require(
      jsonEncode(expected) == utf8.decode(content),
      'Rebuild the container after changing the web dashboard',
    );
    hashes[manifest] = sha256.convert(content).toString();
    hashes[stamp] = sha256
        .convert(tree.file(stamp).readAsBytesSync())
        .toString();
    for (final entry in (expected['hashes'] as Map<String, dynamic>).entries) {
      hashes['$web/${entry.key}'] = entry.value as String;
    }
    final libraries = <String, String>{};
    for (final lib in containerLibraries) {
      final name = '$folder/bundle/lib/$lib';
      final data = tree.file(name).readAsBytesSync();
      checkDockerLibrary(data, target);
      libraries[lib] = hashes[name] = sha256.convert(data).toString();
    }
    final resources = await containerResources(tree.root, tracked: files);
    hashes.addAll(resources);
    final receipt = '$folder/inputs-$target.sha256';
    final sums = tree.file(receipt).readAsBytesSync();
    _require(
      utf8.decode(sums) ==
          containerChecksums(
            commit,
            utf8.decode(content),
            libraries,
            resources,
          ),
      'Container inputs changed. Repeat prepare-container.',
    );
    hashes[receipt] = sha256.convert(sums).toString();
  }
  hashes['$web/version.json'] = sha256.convert(metadataBytes).toString();
  files.addAll(hashes.keys);
  _require(
    FileSystemEntity.typeSync(destination.path, followLinks: false) ==
        FileSystemEntityType.notFound,
    'Archive already exists',
  );
  final temp = await destination.parent.createTemp('.docker-context-');
  try {
    final zip = File(p.join(temp.path, 'context.zip'));
    final encoder = ZipFileEncoder()..create(zip.path);
    final contents = <String, Digest>{};
    void add(String name, List<int> bytes) {
      final path = '$_prefix$name';
      final digest = sha256.convert(bytes);
      _require(!contents.containsKey(path), 'Duplicate bundle entry $name');
      _require(
        !hashes.containsKey(name) || digest.toString() == hashes[name],
        'Checksum mismatch for $name',
      );
      contents[path] = digest;
      encoder.addArchiveFile(ArchiveFile.bytes(path, bytes));
    }

    try {
      // Keep the explicit filename in the server's first-account prompt
      // usable alongside the standard Compose entry point.
      final config = const JsonEncoder.withIndent('  ').convert(compose);
      for (final name in [
        'compose.yaml',
        if (!reference) 'compose.dart.yaml',
      ]) {
        add(name, utf8.encode(config));
      }
      for (final name in files.toList()..sort()) {
        final bytes = await tree.file(name).readAsBytes();
        if (_reviewedCompose.containsKey(name)) {
          _verifyTemplate(name, utf8.decode(bytes));
        } else if (_automation.contains(name) && name.endsWith('.json')) {
          _checkWorkflow(name, bytes);
        }
        add(name, bytes);
      }
    } finally {
      await encoder.close();
    }
    await verifyBundleArchive(zip, contents);
    publishNewFile(zip, destination);
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  if (args.length != 1 ||
      !const ['amd64', 'arm64', '--reference'].contains(args.single)) {
    stderr.writeln(
      'dart run tools/docker_bundle.dart amd64 | arm64 | --reference',
    );
    exitCode = 64;
    return;
  }
  try {
    final ref = args.single == '--reference';
    final root = Directory(Directory.current.resolveSymbolicLinksSync());
    final folder = Directory(p.join(root.path, '.factory'))..createSync();
    _require(
      p.equals(folder.path, folder.resolveSymbolicLinksSync()),
      'Linked output folder',
    );
    final label = ref ? 'Docker' : 'Docker-Dart-${args.single}';
    final out = File(
      p.join(folder.path, 'SoftwareFactory-$label-${_Tree(root).version}.zip'),
    );
    await packageDocker(
      root,
      out,
      ref ? 'reference' : args.single,
      commit: ref ? '' : await sourceRevision(),
    );
    stdout.writeln(out.path);
  } catch (e) {
    stderr.writeln('Docker bundle failed ($e)');
    exitCode = 2;
  }
}
