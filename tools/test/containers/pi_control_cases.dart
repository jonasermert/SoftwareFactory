import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:factory_core/web_manifest.dart';
import 'package:test/test.dart';

import '../../containers/container_inputs.dart';
import '../../pi/pi_backup.dart';
import '../../pi/pi_config.dart';
import '../../pi/pi_control.dart' show PiStack;

String result({String job = 'notifications'}) => jsonEncode({
  'finished': true,
  'status': 'success',
  'data': {
    'resultData': {
      'runData': {
        'Local notifications': [
          {
            'executionStatus': 'success',
            'data': {
              'main': [
                [
                  {
                    'json': {
                      'job': job,
                      'count': 0,
                      'status': 'ok',
                      'changed': false,
                    },
                  },
                ],
              ],
            },
          },
        ],
      },
    },
  },
});

class Engine {
  final volumes = <String>{};
  final log = <String>[];
  String occupant = '', arch = 'aarch64', probe = result();
  bool failImport = false, failArchive = false, startDuringBackup = false;
  Future<String> call(List<String> cmd, Map<String, String> env) async {
    log.add(cmd.join(' '));
    if (cmd.first == 'info') return arch;
    if (cmd.first == 'context') return 'unix:///var/run/docker.sock';
    if (cmd.contains('--services')) return 'dashboard\nn8n';
    if (cmd.first == 'ps') return occupant;
    if (cmd.first == 'volume') {
      if (cmd[1] == 'ls') return volumes.join('\n');
      volumes.add(cmd.last);
      return cmd.last;
    }
    if (cmd.contains('--images')) return 'softwarefactory-tools:arm64-abc123';
    if (cmd.contains('import:credentials') || cmd.contains('import:workflow')) {
      final temp = cmd[cmd.indexOf('-v') + 1].split(':').first;
      final auth = jsonDecode(File('$temp/credentials.json').readAsStringSync())
          .single;
      final data =
          jsonDecode(File('$temp/workflows.json').readAsStringSync()) as List;
      expect(data, hasLength(8));
      expect(data.map((w) => w['id']).toSet(), hasLength(8));
      final token = auth['data']['value'] as String;
      expect(digest(token), env['FACTORY_N8N_SHA256']);
      expect(env.values, isNot(contains(token)));
      expect(auth['data']['name'], 'X-Factory-Automation');
      for (final flow in data) {
        expect(flow['active'], false);
        final node = flow['nodes'].last;
        if (node['parameters']['url'].endsWith('/health')) {
          expect(node['credentials'], isNull);
        } else {
          expect(node['credentials']['httpHeaderAuth']['id'], auth['id']);
        }
      }
      if (cmd.contains('import:credentials'))
        return 'Successfully imported 1 credential.';
      if (failImport) throw const PiError('interrupted');
      return 'Successfully imported 8 workflows.';
    }
    if (cmd.contains('execute')) return probe;
    return '';
  }

  Future<void> run(String op) => PiStack(
    docker: call,
    check: () async {
      log.add('ready');
    },
    archive: (name, dir) async {
      log.add('archive $name');
      if (failArchive) throw const PiError('archive');
      final tar = TarEncoder().encode(
        Archive()..addFile(ArchiveFile.string('snapshot.txt', name)),
      );
      File('${dir.path}/$name.tar.gz').writeAsBytesSync(gzip.encode(tar));
      if (startDuringBackup) occupant = 'earlier-stack';
    },
  ).run(op);
  int times(String sub) => log.where((e) => e.contains(sub)).length;
}

void main() {
  final root = Directory.current;
  late Directory temp;
  late Engine engine;
  final denied = throwsA(isA<PiError>());
  setUp(() {
    engine = Engine();
    temp = Directory.systemTemp.createTempSync('pi-test-');
    Directory.current = temp;
    directory('.pi', private: true);
    for (final path in [
      'config/projects.yaml',
      for (final job in jobs) 'infrastructure/n8n/workflows/factory-$job.json',
    ]) {
      File('softwarefactory/$path').parent.createSync(recursive: true);
      File('${root.path}/$path').copySync('softwarefactory/$path');
    }
  });
  tearDown(() {
    Directory.current = root;
    temp.deleteSync(recursive: true);
  });
  test(
    'fresh install keeps the bearer private and never reimports on restart',
    () async {
      await engine.run('start');
      final token = regular('factory-token.txt').readAsStringSync().trim();
      expect(validKey(token), isTrue);
      expect(regular('.env').readAsStringSync(), isNot(contains(token)));
      expect(regular('factory-token.txt').statSync().mode & 63, 0);
      expect(
        regular(PiStack.stateFile).readAsStringSync(),
        isNot(contains(token)),
      );
      engine.occupant = 'softwarefactory-pi ${Directory.current.path}';
      await engine.run('status');
      await engine.run('stop');
      await engine.run('start');
      expect(engine.times('import:'), 2);
      expect(engine.times('execute'), 1);
      expect(engine.times('ready'), 3);
      expect(engine.log.join(), isNot(contains(token)));
      await expectLater(engine.run('connect'), denied);
    },
  );
  test('workflow retry keeps IDs, removes plaintext staging and validates job response', () async {
    engine.failImport = true;
    await expectLater(engine.run('start'), denied);
    expect(Directory('.pi').listSync().whereType<Directory>(), isEmpty);
    Map read() => jsonDecode(regular(PiStack.stateFile).readAsStringSync());
    final ids = read()['ids'];
    engine.failImport = false;
    engine.probe = result(job: 'health');
    await expectLater(engine.run('start'), denied);
    expect(read()['phase'], 'probe');
    expect(engine.times('up --no-deps'), 0);
    engine.probe = 'log\n${result()}\n';
    await engine.run('start');
    expect(engine.times('import:credentials'), 1);
    expect(engine.times('import:workflow'), 2);
    expect(read()['ids'], ids);
    expect(read()['phase'], 'connected');
  });
  test('old volumes require explicit adoption, previous key, exclusive access and finished backup', () async {
    engine.volumes.addAll([boardVolume, automationVolume]);
    await expectLater(engine.run('start'), denied);
    await expectLater(engine.run('adopt'), denied);
    File('factory-token.txt').writeAsStringSync(randomHex(64));
    engine.occupant = 'other ${Directory.current.path}';
    await expectLater(engine.run('adopt'), denied);
    expect(engine.times('archive'), 0);
    engine.occupant = '';
    engine.failArchive = true;
    await expectLater(engine.run('adopt'), denied);
    expect(absent(PiStack.stateFile), isTrue);
    expect(engine.times(' up '), 0);
    engine.failArchive = false;
    await engine.run('adopt');
    expect(engine.times('volume create'), 0);
    expect(engine.times('import:'), 0);
    expect(
      engine.log.indexOf('archive $automationVolume'),
      lessThan(engine.log.indexWhere((s) => s.contains(' up '))),
    );
    await engine.run('connect');
    expect(engine.times('import:'), 2);
  });
  test('digest-only adoption does not rotate existing credentials', () async {
    engine.volumes.addAll([boardVolume, automationVolume]);
    File('.env').writeAsStringSync('FACTORY_N8N_SHA256=${randomHex(64)}');
    await engine.run('adopt');
    expect(absent('factory-token.txt'), isTrue);
    await expectLater(engine.run('connect'), denied);
    File('factory-token.txt').writeAsStringSync(randomHex(64));
    await expectLater(engine.run('start'), denied);
    await engine.run('stop');
    expect(engine.times('import:'), 0);
  });
  test('an upgraded package rejects inconsistent state and can stop before rollback', () async {
    await engine.run('start');
    await engine.run('stop');
    await engine.run('backup');
    final old = Directory.current;
    final backup = Directory('backups')
        .listSync()
        .whereType<Directory>()
        .single;
    await verifyPiBackup(backup);
    final updated = Directory('${old.path}/updated')..createSync();
    for (final (source, target) in [
      ('${backup.path}/.env', '.env'),
      ('${backup.path}/factory-token.txt', 'factory-token.txt'),
      ('${backup.path}/state.json', PiStack.stateFile),
      (
        'softwarefactory/config/projects.yaml',
        'softwarefactory/config/projects.yaml',
      ),
    ]) {
      final path = '${updated.path}/$target';
      File(path).parent.createSync(recursive: true);
      File(source).copySync(path);
    }
    Directory.current = updated;
    final receipt = File(PiStack.stateFile);
    final original = receipt.readAsStringSync();
    final data = jsonDecode(original) as Map<String, dynamic>;
    final ids = data['ids'] as Map;
    engine.log.clear();
    for (final invalid in [
      'incomplete',
      original.replaceFirst('"phase":', '"phase":"setup","phase":'),
      jsonEncode({...data, 'phase': 'future'}),
      jsonEncode({...data, 'reuse': 'true'}),
      jsonEncode({
        ...data,
        'ids': {...ids, 'notifications': ids['credential']},
      }),
    ]) {
      receipt.writeAsStringSync(invalid);
      await expectLater(engine.run('start'), denied);
      expect(receipt.readAsStringSync(), invalid);
    }
    expect(engine.times(' up '), 0);
    expect(engine.times('import:'), 0);
    await engine.run('stop');
    expect(engine.times(' stop'), 1);
    receipt.writeAsStringSync(original);
    await engine.run('start');
    await engine.run('stop');
    Directory.current = old;
    await engine.run('start');
    expect(File(PiStack.stateFile).readAsStringSync(), original);
    expect(engine.times('volume create'), 0);
    expect(engine.times('import:'), 0);
    expect(engine.times('ready'), 2);
  });
  test(
    'backup publishes a verified private copy of both volumes and metadata',
    () async {
      await engine.run('start');
      engine.occupant = '';
      await engine.run('backup');
      final folder = Directory('backups')
          .listSync()
          .whereType<Directory>()
          .single;
      await verifyPiBackup(folder);
      final listed = folder.listSync().whereType<File>();
      expect(listed.map((file) => file.uri.pathSegments.last).toSet(), {
        ...piBackupFiles,
        'SHA256SUMS',
      });
      expect(folder.statSync().mode & 63, 0);
      expect(listed.every((file) => file.statSync().mode & 63 == 0), isTrue);
      final config = File('${folder.path}/.env');
      expect(config.readAsBytesSync(), File('.env').readAsBytesSync());
      final archive = File('${folder.path}/$boardVolume.tar.gz');
      final original = archive.readAsBytesSync();
      archive.writeAsBytesSync([...original, 0]);
      await expectLater(verifyPiBackup(folder), denied);
      archive.deleteSync();
      await expectLater(verifyPiBackup(folder), denied);
      archive.writeAsBytesSync(original);
      await verifyPiBackup(folder);
      final manifest = File('${folder.path}/SHA256SUMS');
      final sums = manifest.readAsStringSync();
      manifest.writeAsStringSync(sums + sums.split('\n').first + '\n');
      await expectLater(verifyPiBackup(folder), denied);
      manifest.writeAsStringSync(sums);
      final partial = folder.renameSync('${folder.path}.partial');
      await expectLater(verifyPiBackup(partial), denied);
      expect(
        File('.env').readAsBytesSync(),
        File('${partial.path}/.env').readAsBytesSync(),
      );
    },
  );
  test('an occupant appearing during backup blocks adoption', () async {
    engine.volumes.addAll([boardVolume, automationVolume]);
    engine.startDuringBackup = true;
    File('.env').writeAsStringSync('FACTORY_N8N_SHA256=${randomHex(64)}');
    await expectLater(engine.run('adopt'), denied);
    expect(engine.times('archive '), 1);
    expect(absent(PiStack.stateFile), isTrue);
    expect(engine.times(' up '), 0);
    final folder = Directory('backups').listSync().single;
    expect(folder.path, endsWith('.partial'));
  });
  test('missing volume or competing instance stops a restart', () async {
    await engine.run('start');
    engine.occupant = 'softwarefactory-pi /other';
    await expectLater(engine.run('start'), denied);
    await expectLater(engine.run('backup'), denied);
    engine.occupant = '';
    engine.volumes.remove(boardVolume);
    await expectLater(engine.run('start'), denied);
    expect(engine.times('volume create'), 2);
  });
  test(
    'rejects credentials to other destinations, shell input and linked files',
    () async {
      for (final raw in [
        r'N8N_IMAGE=$(id)',
        'COMPOSE_FILE=other',
        'FACTORY_N8N_PROJECT=a\nFACTORY_N8N_PROJECT=b',
        'FACTORY_N8N_COMMIT=main',
      ]) {
        expect(() => configuration(raw), denied);
      }
      Link('.env').createSync('softwarefactory/config/projects.yaml');
      await expectLater(engine.run('start'), denied);
      Link('.env').deleteSync();
      final file = regular('$templates/factory-issues.json');
      file.writeAsStringSync(
        file.readAsStringSync().replaceAll('dashboard:8765', 'outside.invalid'),
      );
      await expectLater(engine.run('start'), denied);
      expect(engine.times('import:'), 0);
    },
  );
  test('verify binds Pi inventory to prepared ARM64 inputs', () async {
    const app = 'softwarefactory';
    const prepared = '$app/.factory/server-arm64';
    const web = '$app/apps/factory_dashboard/build/dart-web';
    const worker = '$app/factory/workers/qa/worker.md';
    const version = '2.0.0-rc.10';
    final revision = 'a' * 40;
    File write(String path, String value) {
      final file = File(path);
      file.parent.createSync(recursive: true);
      return file..writeAsStringSync(value);
    }

    for (final name in [
      'pi',
      'start.sh',
      'compose.yaml',
      'github.yaml',
      'flutter.yaml',
      '$app/infrastructure/Dockerfile.dart',
      '$app/infrastructure/Dockerfile.tools',
      '$app/infrastructure/Dockerfile.dart.dockerignore',
      '$app/infrastructure/Dockerfile.tools.dockerignore',
      for (final path in containerConfiguration) '$app/$path',
      for (final path in requiredDashboardAssets) '$web/$path',
      worker,
    ]) {
      write(name, 'fixture');
    }
    final libs = Directory('$prepared/bundle/lib')..createSync(recursive: true);
    for (final lib in containerLibraries) {
      File('${libs.path}/$lib').writeAsBytesSync(
        List<int>.filled(64, 0)
          ..setAll(0, [127, 69, 76, 70, 2, 1, 1])
          ..setAll(16, [3, 0, 183, 0]),
      );
    }
    write('$app/VERSION', version);
    write('$prepared/factory-commit.txt', revision);
    write(
      '$web/version.json',
      jsonEncode({'package_name': 'factory_dashboard', 'version': version}),
    );
    final manifest = jsonEncode(
      await webManifest(Directory(web), revision, version),
    );
    write('$prepared/web-version.json', manifest);
    write(
      '$prepared/inputs-arm64.sha256',
      await preparedChecksums(
        Directory(app),
        libs,
        'arm64',
        revision,
        manifest,
      ),
    );
    final paths = Directory.current
        .listSync(recursive: true)
        .whereType<File>()
        .map((file) => file.path.substring(Directory.current.path.length + 1))
        .toList();
    Future<void> check([String? omit]) async {
      final lines = [
        for (final path in paths)
          if (path != omit)
            '${sha256.convert(File(path).readAsBytesSync())}  $path',
      ];
      write('SHA256SUMS', lines.join('\n'));
      await verifyFiles();
    }

    await check();
    for (final path in [
      worker,
      '$web/styles.css',
      '$app/config/settings.yaml',
    ]) {
      await expectLater(check(path), denied);
    }
    // A replacement may carry a matching outer checksum and still belong
    // to a different application build.
    for (final path in [
      worker,
      '$web/main.dart.js',
      '$prepared/inputs-arm64.sha256',
      '$prepared/web-version.json',
      '$prepared/factory-commit.txt',
      '${libs.path}/libsqlite3.so',
    ]) {
      final file = File(path);
      final original = file.readAsBytesSync();
      file.writeAsBytesSync([...original, 32]);
      await expectLater(check(), denied);
      file.writeAsBytesSync(original);
    }
    await check();
    expect(engine.log, isEmpty);
  });
  test('GitHub stays separate from SDK execution and Flutter preparation mounts only runner', () async {
    File('github-token.txt').writeAsStringSync('test-secret');
    await engine.run('start');
    expect(engine.times('github.yaml'), greaterThan(0));
    expect(engine.log.join(), isNot(contains('test-secret')));
    for (final path in [
      'flutter/bin/flutter',
      'project/pubspec.yaml',
      'project/pubspec.lock',
      'project/.git/config',
    ]) {
      File('runner/$path').createSync(recursive: true);
    }
    final env = regular('.env');
    env.writeAsStringSync(
      env.readAsStringSync().replaceAll('=softwarefactory', '=demoexpenses') +
          'FACTORY_N8N_COMMIT=${'a' * 40}\n',
    );
    await expectLater(engine.run('prepare'), denied);
    File('github-token.txt').deleteSync();
    await engine.run('prepare');
    expect(absent('.pi/github-token'), isTrue);
    expect(engine.log.last, contains('/opt/runner'));
    expect(engine.log.last, isNot(contains('/data')));
    expect(engine.log.last, endsWith('pub get --enforce-lockfile'));
  });
  test(
    'unsupported architecture and empty file manifest fail closed',
    () async {
      engine.arch = 'x86_64';
      await expectLater(engine.run('start'), denied);
      File('SHA256SUMS').createSync();
      await expectLater(engine.run('verify'), denied);
      expect(engine.volumes, isEmpty);
    },
  );
}
