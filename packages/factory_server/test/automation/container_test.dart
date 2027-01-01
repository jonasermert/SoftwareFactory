import 'dart:io';

import 'package:factory_server/container.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

class _Device implements Stdin {
  _Device(this.hasTerminal, this.echo);
  @override
  final bool hasTerminal;
  final bool? echo;
  @override
  bool get echoMode =>
      echo ?? (throw StdinException('ioctl', const OSError('ENOTTY', 25)));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('Docker null input cannot enter the interactive password flow', () {
    expect(supportsSecretInput(_Device(true, null)), isFalse);
    expect(supportsSecretInput(_Device(false, true)), isFalse);
    for (final echo in [false, true]) {
      expect(supportsSecretInput(_Device(true, echo)), isTrue);
    }
  });
  test('test_root_compose and test_compose keep dashboard restrictions with a separate trial volume', () {
    final config = loadYaml(
      File('../../compose/compose.dart.yaml').readAsStringSync(),
    );
    expect(config['name'], 'softwarefactory-dart');
    final app = config['services']['dashboard'];
    expect(app['ports'], ['127.0.0.1:8765:8765']);
    expect(app['volumes'], [
      'dart-board:/data',
      'projects:/projects',
      '../.factory/runs:/reports:ro',
    ]);
    expect(config['volumes'].keys, ['dart-board', 'projects']);
    // Connecting and cloning projects needs both in the image.
    final recipe = File('../../infrastructure/Dockerfile.dart')
        .readAsStringSync();
    expect(recipe, contains('--no-install-recommends git ca-certificates'));
    expect(recipe, contains('FACTORY_PROJECTS=/projects'));
    expect(app['read_only'], true);
    expect(app['init'], true);
    expect(app['pull_policy'], 'never');
    expect(app['cap_drop'], ['ALL']);
    expect(app['security_opt'], ['no-new-privileges:true']);
    expect(app['healthcheck']['test'], [
      'CMD',
      '/app/bin/factory_server',
      'health',
    ]);
    expect(app['image'], r'factory-migration:${FACTORY_ARCH:-amd64}');
    expect(File('../../infrastructure/Dockerfile.dart').existsSync(), true);
  });

  test('health probe requires a bounded successful local response, rejects redirects and never follows a proxy', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final paths = <String>[];
    var sample = 0;
    server.listen((request) async {
      paths.add(request.uri.path);
      final reply = request.response;
      switch (sample++) {
        case 0:
          reply.write('{"status":"ok"}');
        case 1:
          reply.write('{"status":"offline"}');
        case 2:
          reply.statusCode = 503;
          reply.write('{"status":"ok"}');
        case 3:
          reply.write('broken');
        case 4:
          reply.write('{"status":"ok"}${' ' * 4096}');
        case 5:
          reply.statusCode = 302;
          reply.headers.set('location', '/other');
        default:
          return;
      }
      await reply.close();
    });
    final port = server.port;
    expect(await containerHealthy(port: port), isTrue);
    for (var i = 1; i <= 5; i++) {
      expect(await containerHealthy(port: port), isFalse, reason: 'sample $i');
    }
    expect(paths, List.filled(6, '/api/health'));
    expect(
      await containerHealthy(
        port: port,
        limit: const Duration(milliseconds: 200),
      ),
      isFalse,
    );
    await server.close(force: true);
    expect(await containerHealthy(port: port), isFalse);
  });
  group('container profile', () {
    late Directory state;
    late Dashboard app;
    setUp(() async {
      state = await Directory.systemTemp.createTemp('container-profile-');
      app = await Dashboard.open(Directory('../..'), state);
    });
    tearDown(() async {
      await app.close();
      await state.delete(recursive: true);
    });
    test('test_detached_does_not_create_default_password', () async {
      final lines = <String>[];
      await containerAccount(
        app.access,
        interactive: false,
        prompt: (_) => fail('read stdin'),
        show: lines.add,
      );
      expect(await app.access.empty, isTrue);
      expect(lines.single, contains('access init-admin admin'));
    });
    test('test_interactive_bootstrap_once and mismatch rollback', () async {
      var count = 0;
      final lines = <String>[];
      const credential = 'synthetic local-only password';
      Future<void> start() => containerAccount(
        app.access,
        interactive: true,
        prompt: (_) => ++count == 1 ? 'mismatch' : credential,
        show: lines.add,
      );
      await expectLater(start(), throwsFormatException);
      expect(await app.access.empty, isTrue);
      await start();
      await start();
      expect(count, 4);
      expect(lines, ['Administrator created.']);
      final session = await app.access.login({
        'name': 'admin',
        'password': credential,
      });
      final actor = await app.access.current(
        session.token,
        session.sid.toString(),
      );
      expect(actor['role'], 'admin');
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
