import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import '../container_acceptance.dart' show checkArchitecture;
import '../web_manifest.dart';
import '../web_smoke.dart';

void main() {
  const version = '2.0.0-rc.10';
  final sha = '1' * 40;
  late Directory root;
  File asset(String name) => File('${root.path}/$name');
  setUp(() async {
    root = await Directory.systemTemp.createTemp('assets-');
    addTearDown(() => root.delete(recursive: true));
    for (final path in requiredFlutterAssets) {
      asset(path)
        ..createSync(recursive: true)
        ..writeAsStringSync(
          path == 'index.html'
              ? '<script src="flutter_bootstrap.js"></script>'
              : path,
        );
    }
    asset('version.json').writeAsStringSync(
      jsonEncode({'package_name': 'factory_dashboard', 'version': version}),
    );
  });
  test(
    'a previously stamped dashboard cannot be relabelled for another commit',
    () async {
      final metadata = await webManifest(root, sha, version);
      asset('version.json').writeAsStringSync(jsonEncode(metadata));
      expect(await webManifest(root, sha, version), metadata);
      await expectLater(
        webManifest(root, '2' * 40, version),
        throwsFormatException,
      );
    },
  );

  test(
    'a stamped dashboard rejects changed, extra and missing bytes',
    () async {
      asset('optional.txt').writeAsStringSync('optional');
      final metadata = await webManifest(root, sha, version);
      asset('version.json').writeAsStringSync(jsonEncode(metadata));
      asset('optional.txt').writeAsStringSync('modified');
      await expectLater(webManifest(root, sha, version), throwsFormatException);
      asset('optional.txt').deleteSync();
      await expectLater(webManifest(root, sha, version), throwsFormatException);
      asset('optional.txt').writeAsStringSync('optional');
      asset('extra.txt').writeAsStringSync('another build');
      await expectLater(webManifest(root, sha, version), throwsFormatException);
    },
  );

  test('incomplete previous stamps cannot be silently repaired', () async {
    final metadata = await webManifest(root, sha, version);
    for (final key in ['commit', 'hashes']) {
      asset('version.json')
          .writeAsStringSync(jsonEncode({...metadata}..remove(key)));
      await expectLater(webManifest(root, sha, version), throwsFormatException);
    }
  });

  test('the web output directory cannot itself be a link', () async {
    final parent = await Directory.systemTemp.createTemp('manifest-');
    addTearDown(() => parent.delete(recursive: true));
    final link = await Link('${parent.path}/output').create(root.path);
    await expectLater(
      webManifest(Directory(link.path), sha, version),
      throwsFormatException,
    );
  }, skip: Platform.isWindows);

  test('duplicate version metadata cannot shadow a conflicting build', () async {
    asset('version.json').writeAsStringSync(
      '{"version":"older","version":"$version","package_name":"factory_dashboard"}',
    );
    await expectLater(webManifest(root, sha, version), throwsFormatException);
  });

  test('container preparation refuses stale input before compiling', () async {
    final release = File('${root.path}.version')..writeAsStringSync(version);
    addTearDown(release.delete);
    asset('version.json')
        .writeAsStringSync(jsonEncode(await webManifest(root, sha, version)));
    var calls = 0;
    Future<void> compile() async {
      calls++;
    }

    await expectLater(
      buildWithWebManifest(root, '2' * 40, release, compile),
      throwsFormatException,
    );
    expect(calls, 0);
    final manifest = await buildWithWebManifest(root, sha, release, compile);
    expect(calls, 1);
    expect(manifest, asset('version.json').readAsStringSync());
  });

  test(
    'container preparation detects asset changes during compilation',
    () async {
      final release = File('${root.path}.version')..writeAsStringSync(version);
      addTearDown(release.delete);
      await expectLater(
        buildWithWebManifest(root, sha, release, () async {
          await asset('main.dart.js').writeAsString('another build');
        }),
        throwsStateError,
      );
    },
  );

  test('manifest binds actual bytes and rejects missing or empty files and mixed versions', () async {
    final result = await webManifest(root, sha, version);
    expect(result['commit'], sha);
    expect(
      result['hashes']['main.dart.js'],
      sha256.convert(utf8.encode('main.dart.js')).toString(),
    );
    await expectLater(webManifest(root, sha, '2.0.0'), throwsFormatException);
    asset('main.dart.js').writeAsStringSync('');
    await expectLater(webManifest(root, sha, version), throwsFormatException);
    asset('main.dart.js').deleteSync();
    await expectLater(webManifest(root, sha, version), throwsFormatException);
  });
  if (!Platform.isWindows)
    test('no links in packaged assets', () async {
      Link('${root.path}/other').createSync(asset('index.html').path);
      await expectLater(webManifest(root, sha, version), throwsFormatException);
    });
  test('no traversal, API or absolute URL in manifest', () {
    for (final path in [
      '../a',
      'a/../b',
      'foo%2Fbar',
      'http://localhost/',
      '/a',
      'api/login',
      'version.json',
      r'..\private',
    ]) {
      expect(validWebAsset(path), isFalse, reason: path);
    }
  });
  final status = <String, dynamic>{
    'stored': true,
    'components': {'api': true, 'board': true, 'catalog': true},
    'history': {},
    'at': '2026-01-01T00:00:00+00:00',
    'incidents': [],
    'bulletins': [],
  };
  test('public API rejects unexpected fields and unready services', () {
    checkPublicStatus(status);
    const incident = {'component': 'api', 'start': 42, 'end': null};
    checkPublicStatus({
      ...status,
      'history': {
        'api': {
          '2026-01-01': [1, 2],
        },
      },
      'incidents': [incident],
    });
    for (final patch in [
      {'user': 'private'},
      {'stored': false},
      {'components': {}},
      {
        'components': {...status['components'], 'notes': true},
      },
      {
        'history': {
          'private': {
            '2026-01-01': [1, 2],
          },
        },
      },
      {
        'incidents': [
          {...incident, 'notes': 'internal'},
        ],
      },
      {
        'incidents': [
          {...incident, 'component': 'private'},
        ],
      },
      {
        'bulletins': [
          {'token': 'secret'},
        ],
      },
      {
        'bulletins': [
          {
            'component': 'api',
            'stage': 'x',
            'severity': 'low',
            'published': 'now',
            'at': 'bad',
          },
        ],
      },
    ]) {
      expect(() => checkPublicStatus({...status, ...patch}), throwsStateError);
    }
  });
  test('anonymous loopback smoke checks every response and never follows redirects', () async {
    final manifest = await webManifest(root, sha, version);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var snapshot = 401, redirect = false, followed = false;
    var statusBody = jsonEncode(status);
    server.listen((request) async {
      final path = request.uri.path.substring(1);
      final reply = request.response;
      if (path == 'api/status') {
        reply.write(statusBody);
      } else if (path == 'api/snapshot') {
        reply.statusCode = snapshot;
      } else if (path == 'version.json') {
        reply.write(jsonEncode(manifest));
      } else if (path == 'unexpected') {
        followed = true;
      } else if (redirect) {
        reply.statusCode = 302;
        reply.headers.set('location', '/unexpected');
      } else {
        reply.add(
          asset(path.isEmpty || path == 'status' ? 'index.html' : path)
              .readAsBytesSync(),
        );
      }
      await reply.close();
    });
    final probe = WebProbe(server.port);
    addTearDown(probe.close);
    await probe.smoke(flutter: true);
    for (final invalid in [
      jsonEncode(status)
          .replaceFirst('"stored":true', '"stored":false,"stored":true'),
      jsonEncode({
        ...status,
        'history': {
          'api': {
            '2026-01-01': [2, 1],
          },
        },
      }),
    ]) {
      statusBody = invalid;
      await expectLater(probe.smoke(), throwsStateError);
    }
    statusBody = jsonEncode(status);
    snapshot = 200;
    await expectLater(probe.smoke(), throwsStateError);
    snapshot = 401;
    asset('favicon.png').writeAsStringSync('changed');
    await expectLater(probe.smoke(), throwsStateError);
    redirect = true;
    await expectLater(probe.smoke(), throwsStateError);
    expect(followed, isFalse);
  });
  test(
    'compare served manifests against the local build before fetching assets',
    () async {
      final metadata = await webManifest(root, sha, version);
      final prepared = jsonEncode(metadata);
      var served = prepared;
      final paths = <String>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final path = request.uri.path;
        paths.add(path);
        request.response.write(switch (path) {
          '/api/health' => '{"status":"ok"}',
          '/version.json' => served,
          _ => asset('index.html').readAsStringSync(),
        });
        await request.response.close();
      });
      final probe = WebProbe(server.port);
      addTearDown(probe.close);
      await probe.ready(sha, version, expectedManifest: prepared);
      served = jsonEncode({
        ...metadata,
        'hashes': {...metadata['hashes'], 'main.dart.js': 'a' * 64},
      });
      paths.clear();
      await expectLater(
        probe.smoke(flutter: true, expectedManifest: prepared),
        throwsStateError,
      );
      expect(paths, ['/', '/status', '/version.json']);
      paths.clear();
      await expectLater(
        probe.ready(sha, version, expectedManifest: prepared),
        throwsStateError,
      );
      expect(paths, ['/api/health', '/version.json']);
      served = prepared.replaceFirst('{', '{"hashes":{},');
      paths.clear();
      await expectLater(probe.smoke(flutter: true), throwsStateError);
      expect(paths, ['/', '/status', '/version.json']);
    },
  );
  test(
    'login binds the protected cookie and unique session to the fixture admin',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final name = 'factory_${server.port}';
      final valid = '$name=fixture; Path=/api; HttpOnly; SameSite=Strict';
      var cookie = valid, body = '{"sid":1}';
      var user = {'name': 'admin', 'role': 'admin', 'sid': 1};
      var snapshots = 0;
      server.listen((request) async {
        await request.drain<void>();
        if (request.uri.path == '/api/login') {
          request.response.headers.set('set-cookie', cookie);
          request.response.write(body);
        } else {
          snapshots++;
          expect(request.uri.path, '/api/snapshot');
          expect(request.headers.value('cookie'), '$name=fixture');
          expect(request.headers.value('x-factory-session'), '1');
          request.response.write(jsonEncode({'user': user}));
        }
        await request.response.close();
      });
      Future<void> check() async {
        final client = WebProbe(server.port);
        try {
          await client.login('fixture');
        } finally {
          client.close();
        }
      }

      for (final broken in [
        valid.replaceFirst(name, 'wrong'),
        valid.replaceFirst('/api', '/'),
        valid.replaceFirst('HttpOnly;', ''),
        valid.replaceFirst('Strict', 'Lax'),
      ]) {
        cookie = broken;
        await expectLater(check(), throwsStateError);
      }
      cookie = valid;
      for (final invalid in ['{"sid":0}', '{"sid":2,"sid":1}']) {
        body = invalid;
        await expectLater(check(), throwsStateError);
      }
      expect(snapshots, 0);
      body = '{"sid":1}';
      await check();
      final admin = user;
      for (final change in [
        {'sid': 2},
        {'name': 'other'},
        {'role': 'viewer'},
      ]) {
        user = {...admin, ...change};
        await expectLater(check(), throwsStateError);
      }
      expect(snapshots, 4);
    },
  );
  test('host architecture, daemon and Pi hardware claim must agree', () {
    checkArchitecture('pi-arm64', 'emulated', Abi.linuxX64, 'x86_64');
    checkArchitecture('web-amd64', 'vm', Abi.linuxX64, 'amd64');
    checkArchitecture(
      'pi-arm64',
      'hardware',
      Abi.linuxArm64,
      'aarch64',
      model: 'Raspberry Pi 5',
    );
    expect(
      () => checkArchitecture('pi-arm64', 'vm', Abi.linuxArm64, 'arm64'),
      throwsStateError,
    );
    expect(
      () => checkArchitecture(
        'pi-arm64',
        'hardware',
        Abi.linuxArm64,
        'aarch64',
        model: 'server',
      ),
      throwsStateError,
    );
    expect(
      () => checkArchitecture('web-amd64', 'vm', Abi.linuxArm64, 'amd64'),
      throwsStateError,
    );
    expect(
      () => checkArchitecture('web-amd64', 'vm', Abi.linuxX64, 'arm64'),
      throwsStateError,
    );
    expect(
      () => checkArchitecture('other', 'emulated', Abi.linuxX64, 'arm64'),
      throwsStateError,
    );
  });

  test(
    'reference smoke rejects leaked bulletin notes and nonempty damaged assets',
    () async {
      const paths = [
        'index.html',
        'factory.js',
        'Dashboard.js',
        'Status.js',
        'shared.js',
        'assets/index.css',
        'factory.svg',
        'NOTICES.md',
        'fonts/Geist.ttf',
        'fonts/GeistMono.ttf',
        'fonts/OFL.txt',
      ];
      final files = {
        for (final name in paths)
          name: utf8.encode(
            name == 'index.html' ? '<script src="/factory.js"></script>' : name,
          ),
      };
      final hashes = {
        for (final e in files.entries)
          e.key: sha256.convert(e.value).toString(),
      };
      final bulletin = <String, dynamic>{
        'component': 'api',
        'stage': 'Observation',
        'severity': 'high',
        'published': 'Test',
        'at': 1,
      };
      final service = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => service.close(force: true));
      service.listen((request) async {
        final path = request.uri.path.substring(1);
        final reply = request.response;
        switch (path) {
          case 'api/status':
            reply.write(
              jsonEncode({
                ...status,
                'bulletins': [bulletin],
              }),
            );
          case 'api/snapshot':
            reply.statusCode = 401;
          case 'version.json':
            reply.write(jsonEncode({'hashes': hashes}));
          default:
            reply.add(
              files[path.isEmpty || path == 'status' ? 'index.html' : path]!,
            );
        }
        await reply.close();
      });
      final client = WebProbe(service.port);
      addTearDown(client.close);
      await client.smoke(flutter: false);
      bulletin['notes'] = ['intern'];
      await expectLater(
        client.smoke(flutter: false),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'reason',
            contains('public bulletin'),
          ),
        ),
      );
      bulletin.remove('notes');
      files['Status.js'] = utf8.encode('broken');
      await expectLater(
        client.smoke(flutter: false),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'reason',
            contains('Status.js'),
          ),
        ),
      );
    },
  );
}
