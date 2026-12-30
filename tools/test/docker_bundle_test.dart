import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart' show requiredWebFiles;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../container_inputs.dart';
import '../docker_bundle.dart';
import '../web_manifest.dart';

void main() {
  const base = 'apps/factory_dashboard/build/';
  const version = '2.0.0-rc.10';
  final commit = 'a' * 40;
  const stamp = '.factory/server-amd64/';
  late Directory root;
  late File output;
  File file(String name) => File(p.joinAll([root.path, ...name.split('/')]));
  void write(String name, String body) {
    final f = file(name);
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(body);
  }

  Uint8List elf(int machine) => Uint8List(64)
    ..setAll(0, [127, 69, 76, 70, 2, 1, 1])
    ..setAll(16, [3, 0, machine, 0]);
  Future<void> native() async {
    for (final path in requiredFlutterAssets) {
      write('${base}dart-web/$path', 'asset');
    }
    write(
      '${base}dart-web/version.json',
      jsonEncode({'package_name': 'factory_dashboard', 'version': version}),
    );
    final manifest = await webManifest(
      file('${base}dart-web/version.json').parent,
      commit,
      version,
    );
    write('${stamp}web-version.json', jsonEncode(manifest));
    write('${stamp}factory-commit.txt', commit);
    for (final lib in ['libdartaotfactory_server.so', 'libsqlite3.so']) {
      final item = file('${stamp}bundle/lib/$lib');
      item.parent.createSync(recursive: true);
      item.writeAsBytesSync(elf(62));
    }
    write(
      '${stamp}inputs-amd64.sha256',
      await preparedChecksums(
        root,
        Directory(file('${stamp}bundle/lib').path),
        'amd64',
        commit,
        jsonEncode(manifest),
      ),
    );
  }

  Future<void> build([String target = 'amd64']) =>
      packageDocker(root, output, target, commit: commit);
  Map<String, ArchiveFile> unpack() {
    final zip = ZipDecoder().decodeBytes(
      output.readAsBytesSync(),
      verify: true,
    );
    expect(zip.every((f) => f.name.startsWith('softwarefactory/')), isTrue);
    return {
      for (final f in zip) f.name.substring('softwarefactory/'.length): f,
    };
  }

  setUp(() async {
    final temp = Directory.systemTemp.createTempSync('docker test ');
    addTearDown(() => temp.deleteSync(recursive: true));
    root = Directory(temp.resolveSymbolicLinksSync());
    output = file('out.zip');
    for (final name in [
      'LICENSE',
      'THIRD_PARTY_NOTICES.md',
      'infrastructure/README.md',
      'docs/project-overview.md',
      'docs/windows.md',
      'docs/previews/web-overview.png',
      'factory/factory.yaml',
      'config/projects.yaml',
      'config/settings.yaml',
      'config/github_ids.json',
      'campaigns/regression-pilot.yaml',
      'campaigns/ci-observation.json',
      'campaigns/pilot-observation.json',
      'factory/workers/qa/worker.md',
      'requirements-dev.txt',
      'scripts/docker_start.py',
      'scripts/dashboard.py',
      'scripts/extensions/p120.py',
      'scripts/extensions/lab/b221.py',
      'scripts/acceptance/readiness.py',
      'infrastructure/Dockerfile',
      'infrastructure/Dockerfile.dockerignore',
      'infrastructure/Dockerfile.dart',
      'infrastructure/Dockerfile.dart.dockerignore',
    ]) {
      write(name, 'tracked');
    }
    for (final name in ['compose.reference.yaml', 'compose.dart.yaml']) {
      write(name, File(name).readAsStringSync());
    }
    for (final name in [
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
      for (final file in Directory(
        'infrastructure/n8n/workflows',
      ).listSync().whereType<File>())
        if (file.path.endsWith('.json')) p.posix.joinAll(p.split(file.path)),
    ]) {
      write(name, File(name).readAsStringSync());
    }
    write('infrastructure/n8n/workflows/local.json', 'private');
    write('infrastructure/n8n/.env', 'private');
    write('VERSION', version);
    for (final args in [
      ['init', '-q'],
      ['add', '.'],
    ]) {
      final res = await Process.run('git', args, workingDirectory: root.path);
      expect(res.exitCode, 0, reason: res.stderr.toString());
    }
    write('scripts/private.py', 'private');
    write('config/secrets.yaml', 'private');
    write('.factory/runs/secret', 'private');
  });

  for (final lib in ['libdartaotfactory_server.so', 'libsqlite3.so']) {
    test('rejects replaced same-architecture $lib after preparation', () async {
      await native();
      file('${stamp}bundle/lib/$lib').writeAsBytesSync([...elf(62), 1]);
      await expectLater(build(), throwsFormatException);
      expect(output.existsSync(), isFalse);
    });
  }

  test(
    'missing or truncated checksum list requires fresh preparation',
    () async {
      await native();
      final receipt = file('${stamp}inputs-amd64.sha256');
      receipt.writeAsStringSync(receipt.readAsLinesSync().first + '\n');
      await expectLater(build(), throwsFormatException);
      receipt.deleteSync();
      await expectLater(build(), throwsFormatException);
      expect(output.existsSync(), isFalse);
    },
  );

  for (final name in [
    'compose.ollama.yaml',
    'infrastructure/n8n/examples/issue-drafts.json',
  ]) {
    test('rejects an unreviewed $name', () async {
      await native();
      write(name, file(name).readAsStringSync() + '\n');
      await expectLater(build(), throwsFormatException);
      expect(output.existsSync(), isFalse);
    });
  }

  for (final name in [
    'factory/factory.yaml',
    'factory/workers/qa/worker.md',
    'config/settings.yaml',
    'config/projects.yaml',
    'config/github_ids.json',
    'campaigns/regression-pilot.yaml',
    'campaigns/pilot-observation.json',
    'campaigns/ci-observation.json',
  ]) {
    test('rejects a changed runtime input $name', () async {
      await native();
      write(name, 'changed after preparation');
      await expectLater(build(), throwsFormatException);
      expect(output.existsSync(), isFalse);
    });
  }

  test('a local worker must not be added to a tracked ZIP', () async {
    write('factory/workers/local/worker.md', 'local');
    await native();
    await expectLater(build(), throwsFormatException);
    expect(output.existsSync(), isFalse);
  });

  test('nested worker files stay outside the runtime inventory', () async {
    write('factory/workers/qa/skills/local/SKILL.md', 'local');
    await native();
    await build();
    final entries = unpack();
    expect(
      entries,
      isNot(contains('factory/workers/qa/skills/local/SKILL.md')),
    );
    expect(
      utf8.decode(entries['${stamp}inputs-amd64.sha256']!.content),
      isNot(contains('SKILL.md')),
    );
  });

  test('preparation rejects a linked worker before hashing it', () async {
    final worker = file('factory/workers/qa/worker.md');
    worker.deleteSync();
    Link(worker.path).createSync(file('config/projects.yaml').path);
    await expectLater(native(), throwsFormatException);
    expect(file('${stamp}inputs-amd64.sha256').existsSync(), isFalse);
  }, skip: Platform.isWindows);

  test('Dart context pins one platform and omits unrelated files', () async {
    await native();
    await build();
    final entries = unpack();
    final service = jsonDecode(
      utf8.decode(entries['compose.yaml']!.content),
    )['services']['dashboard'];
    expect(
      entries['compose.dart.yaml']!.content,
      entries['compose.yaml']!.content,
    );
    expect(service['platform'], 'linux/amd64');
    expect(service['build']['dockerfile'], 'infrastructure/Dockerfile.dart');
    expect(service['volumes'], contains('dart-board:/data'));
    expect(service['ports'], ['127.0.0.1:8765:8765']);
    expect(entries, contains('${stamp}bundle/lib/libsqlite3.so'));
    expect(entries, contains('compose.n8n.yaml'));
    final sums = utf8.decode(entries['${stamp}inputs-amd64.sha256']!.content);
    final staged = {
      for (final name in containerConfiguration) name: name,
      'factory/workers/qa/worker.md': 'factory/workers/qa/worker.md',
      'factory-commit.txt': '${stamp}factory-commit.txt',
      '${base}dart-web/version.json': '${stamp}web-version.json',
      for (final lib in containerLibraries)
        'lib/$lib': '${stamp}bundle/lib/$lib',
      for (final asset in requiredFlutterAssets)
        '${base}dart-web/$asset': '${base}dart-web/$asset',
    };
    expect(
      const LineSplitter().convert(sums),
      orderedEquals([
        for (final key in staged.keys.toList()..sort())
          '${sha256.convert(entries[staged[key]]!.content)}  $key',
      ]),
    );
    expect(entries, contains('docs/n8n.md'));
    expect(entries, contains('docs/n8n-cloud.md'));
    expect(entries, contains('compose.n8n-cloud.yaml'));
    expect(entries, contains('compose.ollama.yaml'));
    expect(entries, contains('docs/n8n-local-model.md'));
    expect(entries, contains('infrastructure/n8n/examples/issue-drafts.json'));
    expect(entries, contains('compose.flutter.yaml'));
    expect(entries, contains('infrastructure/flutter/Dockerfile'));
    expect(entries, contains('infrastructure/flutter/runner.dart'));
    expect(entries, contains('compose.agent.yaml'));
    expect(entries, contains('infrastructure/agent/gateway.dart'));
    expect(
      entries.keys.where((name) => name.startsWith('infrastructure/n8n/')),
      hasLength(10),
    );
    expect(entries, isNot(contains('infrastructure/n8n/workflows/local.json')));
    expect(entries, contains('${base}dart-web/main.dart.js'));
    expect(
      entries.keys.where(
        (name) =>
            name.endsWith('.py') ||
            name.contains('secret') ||
            name.contains('requirements'),
      ),
      isEmpty,
    );
    final original = sha256.convert(output.readAsBytesSync());
    await expectLater(build(), throwsFormatException);
    expect(sha256.convert(output.readAsBytesSync()), original);
  });

  test(
    'a different server revision, library or asset cannot be published',
    () async {
      await native();
      write('${stamp}factory-commit.txt', 'b' * 40);
      await expectLater(build(), throwsFormatException);
      write('${stamp}factory-commit.txt', commit);
      file('${stamp}bundle/lib/libsqlite3.so').writeAsBytesSync(elf(183));
      await expectLater(build(), throwsFormatException);
      file('${stamp}bundle/lib/libsqlite3.so').writeAsBytesSync(elf(62));
      write('${base}dart-web/main.dart.js', 'modified');
      await expectLater(build(), throwsFormatException);
      expect(output.existsSync(), isFalse);
    },
  );

  test(
    'Dart bundles reject missing or credential-bound workflow exports',
    () async {
      await native();
      const name = 'infrastructure/n8n/workflows/factory-agents.json';
      final doc = jsonDecode(file(name).readAsStringSync());
      doc['nodes'].last['credentials'] = {
        'httpHeaderAuth': {'name': 'private'},
      };
      write(name, jsonEncode(doc));
      await expectLater(build(), throwsFormatException);
      doc["nodes"].last.remove("credentials");
      final params = doc["nodes"].last["parameters"];
      params["sendHeaders"] = true;
      write(name, jsonEncode(doc));
      await expectLater(build(), throwsFormatException);
      params.remove("sendHeaders");
      params["url"] = "https://example.invalid";
      write(name, jsonEncode(doc));
      await expectLater(build(), throwsFormatException);
      file(name).deleteSync();
      await expectLater(build(), throwsFormatException);
      expect(output.existsSync(), isFalse);
    },
  );

  test(
    'reference archive contains only tracked modules and hashed client assets',
    () async {
      final hashes = <String, String>{};
      for (final path in requiredWebFiles.where(
        (name) => name != 'version.json',
      )) {
        write('${base}web/$path', 'file');
        hashes[path] = sha256.convert(utf8.encode('file')).toString();
      }
      write(
        '${base}web/version.json',
        jsonEncode({'version': version, 'hashes': hashes}),
      );
      write('${base}web/private.map', 'private');
      write('${base}web/factory.js', 'edited');
      await expectLater(build('reference'), throwsFormatException);
      expect(output.existsSync(), isFalse);
      write('${base}web/factory.js', 'file');
      await build('reference');
      final entries = unpack();
      final service = jsonDecode(
        utf8.decode(entries['compose.yaml']!.content),
      )['services']['dashboard'];
      expect(entries.containsKey('compose.dart.yaml'), false);
      expect(entries.keys.where((name) => name.contains('n8n')), isEmpty);
      expect(service['build']['args'], {'WEB_SOURCE': 'bundled'});
      expect(entries, contains('scripts/extensions/p120.py'));
      expect(entries, contains('scripts/extensions/lab/b221.py'));
      expect(entries, contains('scripts/acceptance/readiness.py'));
      expect(
        entries.keys.where(
          (name) => name.contains('private') || name.contains('secret'),
        ),
        isEmpty,
      );
    },
  );

  test(
    'reject a linked parent even when all assets have the expected hash',
    () async {
      await native();
      final folder = Directory(p.join(root.path, 'config'));
      final moved = folder.renameSync(p.join(root.path, 'elsewhere'));
      Link(folder.path).createSync(moved.path);
      await expectLater(build(), throwsFormatException);
      expect(output.existsSync(), isFalse);
    },
    skip: Platform.isWindows
        ? 'Creating a directory link requires developer mode'
        : false,
  );

  test(
    'rejects unreviewed host access or storage changes before publication',
    () async {
      await native();
      for (final (name, before, after) in [
        ('compose.dart.yaml', 'dart-board:/data', 'board:/data'),
        (
          'compose.dart.yaml',
          'read_only: true',
          'read_only: true\n    privileged: true',
        ),
        ('compose.dart.yaml', ':/reports:ro', ':/reports:rw'),
        ('compose.n8n.yaml', '127.0.0.1:', '0.0.0.0:'),
        ('compose.n8n-cloud.yaml', 'cap_drop: [ALL]', 'privileged: true'),
        ('compose.flutter.yaml', 'projects:/projects', 'dart-board:/data'),
        (
          'infrastructure/n8n/cloud/factory-cloud.json',
          'factory.example.com',
          'example.invalid',
        ),
        ('compose.n8n.yaml', ':/workflows:ro', ':/workflows:rw'),
        ('compose.n8n.yaml', 'n8n_data:/home', '/:/home'),
        (
          'compose.n8n.yaml',
          'environment:',
          'command: override\n    environment:',
        ),
      ]) {
        final original = file(name).readAsStringSync();
        expect(original, contains(before));
        write(name, original.replaceFirst(before, after));
        await expectLater(
          build(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains(name),
            ),
          ),
        );
        expect(output.existsSync(), isFalse);
        write(name, original);
      }
      final ref = file('compose.reference.yaml').readAsStringSync();
      expect(
        () => bundleCompose(
          ref.replaceFirst('context: .', 'context: ..'),
          'reference',
        ),
        throwsFormatException,
      );
    },
  );

  test('reviewed templates package on Windows with CRLF', () async {
    await native();
    for (final name in ['compose.dart.yaml', 'compose.n8n.yaml']) {
      write(name, file(name).readAsLinesSync().join('\r\n') + '\r\n');
    }
    await build();
    expect(unpack(), contains('compose.n8n.yaml'));
  });

  test('arm64 and amd64 are not interchangeable, unsafe Compose fails', () {
    checkDockerLibrary(elf(183), 'arm64');
    expect(() => checkDockerLibrary(elf(62), 'arm64'), throwsFormatException);
    expect(() => checkDockerLibrary([], 'amd64'), throwsFormatException);
    final source = File('compose.dart.yaml').readAsStringSync();
    expect(
      () => bundleCompose(source.replaceFirst('127.0.0.1', '0.0.0.0'), 'arm64'),
      throwsFormatException,
    );
    expect(
      bundleCompose(source, 'arm64')['services']['dashboard']['image'],
      'factory-migration:arm64',
    );
  });
}
