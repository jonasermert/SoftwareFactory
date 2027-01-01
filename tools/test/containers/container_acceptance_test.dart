import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:factory_core/platform_evidence.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../containers/container_acceptance.dart';
import '../../web/web_manifest.dart';

void main() {
  final revision = 'a' * 40;
  const version = '2.0.0-rc.10';
  late Directory temp;
  late PlatformEvidence evidence;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('platform-');
    addTearDown(() => temp.delete(recursive: true));
    evidence = PlatformEvidence(
      target: 'web-amd64',
      mode: 'emulated',
      commit: revision,
      version: version,
      runtime: '28.5.2',
    );
  });

  test('every probe name is a valid Docker image name', () {
    // Path component of the Docker image reference grammar.
    final valid = RegExp(r'^[a-z0-9]+(?:(?:\.|_{1,2}|-+)[a-z0-9]+)*$');
    // This generated name stopped the AMD64 container check.
    expect('factory-probe-_u9elgo1edd56xbqyahrizcx', isNot(matches(valid)));
    final names = List.generate(10000, (_) => probeName());
    expect(names, everyElement(matches(valid)));
    expect(names.toSet(), hasLength(names.length));
  });

  test('interrupted startup removes the allocated container and volume and redacts failure details', () async {
    final calls = <List<String>>[];
    await expectLater(
      exerciseContainer(
        evidence,
        build: () async => jsonEncode({'commit': revision, 'version': version}),
        docker: (args, {input}) async {
          calls.add(args);
          return switch (args.first) {
            'volume' => args.last,
            'run' => '{"status":200}',
            'create' => 'owned-id',
            'start' => throw StateError('sensitive failure'),
            'rm' => 'owned-id',
            _ => fail('unexpected operation'),
          };
        },
      ),
      throwsStateError,
    );
    expect(calls.first.last, matches(RegExp(r'^factory-probe-[0-9a-f]{36}$')));
    final stored = (await evidence.save(temp)).readAsStringSync();
    expect(stored, isNot(contains('sensitive')));
    expect(stored, isNot(contains('owned-id')));
    final checks = jsonDecode(stored)['checks'] as Map;
    expect(checks['container']['status'], 'failed');
    expect(
      checks.values.skip(1).map((e) => e['status']),
      everyElement('skipped'),
    );
    expect(calls[calls.length - 2], ['rm', '-f', 'owned-id']);
    expect(calls.last, ['volume', 'rm', calls.first.last]);
  });

  test(
    'the native ARM job verifies both the image and relocated Pi package',
    () {
      final workflow = loadYaml(
        File('.github/workflows/pure-dart.yml').readAsStringSync(),
      );
      expect(
        workflow['on']['pull_request']['paths'],
        containsAll([
          'infrastructure/pi/**',
          'tools/pi/pi_*.dart',
          'tools/release/bundle_archive.dart',
        ]),
      );
      final jobs = workflow['jobs'];
      final build = jobs['build-arm64']['steps'] as List;
      final upload = build.singleWhere(
        (step) => step['uses'] == 'actions/upload-artifact@v7',
      );
      final artifact = upload['with'];
      expect(
        artifact['path'].split('\n'),
        containsAll([
          'web-arm64.json',
          'check-arm64',
          'arm64.tar',
          'pi-arm64.zip',
        ]),
      );
      final pack = build.singleWhere(
        (step) =>
            step['name'] ==
            'Assemble the Pi stack from the prepared ARM64 inputs',
      )['run'];
      expect(
        build.takeWhile((step) => step != upload).map((step) => step['run']),
        containsAllInOrder([
          'dart run tools/dart_distribution.dart container arm64',
          pack,
          'docker save factory-migration:arm64 --output arm64.tar',
          'cp .factory/server-arm64/web-version.json web-arm64.json',
        ]),
      );
      expect(const LineSplitter().convert(pack), [
        r'dart run tools/pi/pi_bundle.dart . "$RUNNER_TEMP/pi-arm64.zip"',
        r'cp "$RUNNER_TEMP/pi-arm64.zip" pi-arm64.zip',
      ]);
      final arm = jobs['arm64'];
      expect(arm['needs'], 'build-arm64');
      expect(arm['runs-on'], 'ubuntu-24.04-arm');
      final steps = arm['steps'] as List;
      expect(steps.first['with']['name'], artifact['name']);
      expect(
        steps.map((step) => step['run']),
        containsAllInOrder([
          'docker load --input arm64.tar',
          './check-arm64 container arm64',
          './check-arm64 restart-arm64 web-arm64.json',
        ]),
      );
      final verify = steps.singleWhere(
        (step) =>
            step['name'] == 'Verify the relocated Pi package on the ARM runner',
      )['run'];
      expect(const LineSplitter().convert(verify), [
        'unzip -tq pi-arm64.zip',
        r'unzip -q pi-arm64.zip -d "$RUNNER_TEMP/portable"',
        r'cd "$RUNNER_TEMP/portable/pi-stack"',
        'test -x pi',
        './pi verify',
      ]);
    },
  );

  final id = 'sha256:${"f" * 64}';
  test(
    'an ARM transfer must match the runner, daemon, image and checkout',
    () async {
      final metadata = jsonEncode({
        'commit': revision,
        'version': version,
        'package_name': 'factory_dashboard',
        'hashes': {},
      });
      Future<void> attempt({
        Abi? host,
        String? sha,
        String? manifest,
        String daemon = 'arm64',
        String context = 'default',
        String? image,
        bool remote = false,
      }) async {
        final calls = <String>[];
        await expectLater(
          checkArmTransfer(
            manifest ?? metadata,
            environment: {
              'GITHUB_SHA': sha ?? revision,
              if (remote) 'DOCKER_HOST': 'tcp://invalid',
            },
            host: host ?? Abi.linuxArm64,
            docker: (args, {input}) async {
              calls.add(args.first);
              return switch (args.first) {
                'context' => context,
                'info' => daemon,
                'image' => image ?? 'linux/arm64 $id',
                _ => fail('transfer must stop before creating resources'),
              };
            },
          ),
          throwsStateError,
        );
        expect(calls, isNot(contains('volume')));
      }

      await attempt(host: Abi.linuxX64);
      await attempt(sha: 'b' * 40);
      await attempt(remote: true);
      await attempt(context: 'remote');
      await attempt(daemon: 'x86_64');
      await attempt(image: 'linux/amd64 $id');
      await attempt(image: 'linux/arm64 factory-migration:arm64');
      await attempt(manifest: '{}');
    },
  );

  Future<void> checkRestart(
    bool replace, {
    bool transfer = false,
    bool lostHistory = false,
  }) async {
    final root = Directory.current;
    final state = Directory(p.join(temp.path, 'state'));
    final web = Directory(p.join(temp.path, 'web'))..createSync();
    for (final name in requiredFlutterAssets) {
      final file = File(p.join(web.path, name));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        name == 'index.html'
            ? '<script src="flutter_bootstrap.js"></script>'
            : name,
      );
    }
    final metadata = File(p.join(web.path, 'version.json'));
    metadata.writeAsStringSync(
      jsonEncode({'package_name': 'factory_dashboard', 'version': version}),
    );
    metadata.writeAsStringSync(
      jsonEncode(await webManifest(web, revision, version)),
    );
    HttpServer? server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    Dashboard? app;
    var starts = 0;
    final mutations = <(int, int)>[];
    final revoked = <int>[];
    String? secret;
    Future<void> stop() async {
      await server?.close(force: true);
      server = null;
      await app?.close();
      app = null;
    }

    addTearDown(stop);
    Future<Dashboard> open() => Dashboard.open(root, state, web: web);
    Future<String> docker(List<String> args, {String? input}) async {
      if (transfer && ['run', 'create'].contains(args.first)) {
        expect(args, containsAllInOrder(['--platform', 'linux/arm64', id]));
        expect(args, isNot(contains('factory-migration:arm64')));
      }
      if (secret != null) expect(args.join(' '), isNot(contains(secret!)));
      switch (args.first) {
        case 'context':
          return 'default';
        case 'info':
          return 'aarch64';
        case 'image':
          expect(args.last, 'factory-migration:arm64');
          return 'linux/arm64 $id';
        case 'volume':
          return args.last;
        case 'run':
          expect(
            args,
            containsAllInOrder([
              '--network',
              'none',
              '--read-only',
              '--cap-drop',
              'ALL',
              'desktop',
            ]),
          );
          final request = jsonDecode(input!);
          expect(request['path'], 'setup');
          final data = jsonDecode(request['body']);
          secret = data['password'];
          final setup = await open();
          try {
            await setup.access.bootstrap(data['name'], secret!);
          } finally {
            await setup.close();
          }
          return '{"status":200}';
        case 'create':
          expect(args, contains('127.0.0.1:$port:8765'));
          return 'local-id';
        case 'start':
          starts++;
          if (replace && starts == 2) {
            // Simulate a second self-consistent build from the same commit.
            File(p.join(web.path, 'main.dart.js'))
                .writeAsStringSync('different build');
            metadata.writeAsStringSync(
              jsonEncode({
                'package_name': 'factory_dashboard',
                'version': version,
              }),
            );
            metadata.writeAsStringSync(
              jsonEncode(await webManifest(web, revision, version)),
            );
          }
          server ??= await HttpServer.bind(InternetAddress.loopbackIPv4, port);
          app = await open();
          if (lostHistory && starts == 2) {
            // Only this test's disposable store. Keep task ID, revision,
            // title and event count unchanged but lose the edit details.
            await app!.db.customStatement(
              "UPDATE task_events SET message='' WHERE kind='edited'",
            );
          }
          final handler = app!.handler(port);
          io.serveRequests(server!, (request) async {
            final response = await handler(request);
            if (request.url.path == 'api/tasks') {
              mutations.add((starts, response.statusCode));
            }
            if (request.url.path == 'api/snapshot' &&
                response.statusCode == 401 &&
                request.headers.containsKey('cookie')) {
              revoked.add(starts);
            }
            return response;
          });
          return args.last;
        case 'exec':
          return transfer ? 'aarch64' : 'x86_64';
        case 'stop':
        case 'rm':
          await stop();
          return args.last;
        default:
          fail('unexpected operation');
      }
    }

    final exercise = transfer
        ? checkArmTransfer(
            metadata.readAsStringSync(),
            environment: {'GITHUB_SHA': revision},
            host: Abi.linuxArm64,
            port: port,
            docker: docker,
          )
        : exerciseContainer(
            evidence,
            port: port,
            build: metadata.readAsString,
            docker: docker,
          );
    if (lostHistory) {
      await expectLater(exercise, throwsStateError);
      final checks = evidence.report()['checks'];
      expect(checks['statusAfter']['status'], 'passed');
      expect(checks['persisted']['status'], 'failed');
      expect(mutations, [(1, 200), (1, 200), (1, 409)]);
      expect(server, isNull);
      return;
    }
    if (replace) {
      await expectLater(exercise, throwsStateError);
      expect(starts, 2);
      final checks = evidence.report()['checks'];
      expect(checks['restart']['status'], 'failed');
      expect(checks['relogin']['status'], 'skipped');
      expect(revoked, [1]);
      expect(server, isNull);
      return;
    }
    await exercise;
    expect(starts, 2);
    expect(mutations, [(1, 200), (1, 200), (1, 409)]);
    expect(revoked, [1, 2]);
    if (transfer) {
      expect(server, isNull);
      return;
    }
    final report = evidence.report();
    expect(jsonEncode(report), isNot(contains(secret!)));
    final checks = report['checks'] as Map;
    expect(checks.length, 8);
    expect(checks.values.map((e) => e['status']), everyElement('passed'));
  }

  test(
    'real loopback authentication, asset hashes and task survive closing and reopening Drift',
    () => checkRestart(false),
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test(
    'loaded ARM image reopens the same volume using its immutable ID',
    () => checkRestart(false, transfer: true),
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test(
    'a matching card title and revision cannot hide lost history on restart',
    () => checkRestart(false, lostHistory: true),
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test(
    'a different dashboard with the same revision fails before relogin',
    () => checkRestart(true),
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
