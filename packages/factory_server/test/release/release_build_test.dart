import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';
import 'package:shelf/shelf.dart';

import '../desktop/security_test.dart' show admin, Fixture, code, key;

class _Provider implements ReleaseTransport {
  bool collision = false, wrongDigest = false, wrongOwner = false;
  int patches = 0, refs = 0;
  late RowData job, draft;
  @override
  Future<dynamic> api(String path, {RowData? body, String? method}) async {
    final prefix = 'repos/${job["repository"]}';
    if (path == 'user')
      return {'login': wrongOwner ? 'someone' : 'sample_apps'};
    if (path == prefix)
      return {
        'full_name': job['repository'],
        'fork': false,
        'archived': false,
        'permissions': {'push': true},
      };
    if (path == '$prefix/commits/${job["head"]}') return {'sha': job['head']};
    if (path.contains('matching-refs'))
      return [
        if (collision) {'ref': 'refs/tags/${job["tag"]}'},
      ];
    if (path == '$prefix/releases') return draft = {...body!, 'id': 34};
    if (path == '$prefix/releases/34') {
      if (method == 'PATCH') {
        patches++;
        return {...draft, ...body!};
      }
      return {
        ...draft,
        'assets': [
          {
            'name': job['file'],
            'state': 'uploaded',
            'size': job['size'],
            'digest': wrongDigest ? 'changed' : 'sha256:${job["sha256"]}',
          },
        ],
      };
    }
    if (path == '$prefix/git/refs') {
      refs++;
      return {
        'ref': body!['ref'],
        'object': {'sha': body['sha']},
      };
    }
    if (path.contains('/git/ref/tags/'))
      return {
        'object': {'sha': job['head']},
      };
    throw StateError(path);
  }

  @override
  Future<void> upload(
    String repo,
    String tag,
    int id,
    File file,
    int size,
  ) async {
    expect(id, 34);
    expect(file.lengthSync(), size);
  }
}

void main() {
  late Fixture f;
  late ReleaseManager manager;
  late _Provider remote;
  late File spec;
  var fail = false;
  Future<void> commit(String message) async {
    await f.git(['add', '.']);
    await f.git([
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.com',
      'commit',
      '-m',
      message,
    ]);
  }

  setUp(() async {
    f = Fixture();
    await f.init();
    remote = _Provider();
    fail = false;
    spec = File('${f.dir.path}/pubspec.yaml')
      ..writeAsStringSync(
        'name: $key\nversion: 1.0.0+4 # keep\nenvironment:\n  sdk: ^3.10.0\ndependencies:\n  flutter: {sdk: flutter}\ndev_dependencies:\n  flutter_test: {sdk: flutter}\n',
      );
    for (final path in ['web', 'lib', 'test'])
      Directory('${f.dir.path}/$path').createSync();
    File('${f.dir.path}/lib/main.dart').writeAsStringSync(
      "import 'package:flutter/widgets.dart';\nint sum(int a,int b)=>a+b;\nvoid main()=>runApp(Text(sum(1,2).toString(),textDirection:TextDirection.ltr));\n",
    );
    File('${f.dir.path}/web/index.html').writeAsStringSync(
      '<html><body><script src="flutter_bootstrap.js"></script></body></html>',
    );
    File('${f.dir.path}/test/app_test.dart').writeAsStringSync(
      "import 'package:flutter_test/flutter_test.dart';\nimport 'package:$key/main.dart';\nvoid main(){test('sum',()=>expect(sum(1,2),3));}\n",
    );
    File('${f.dir.path}/.gitignore').writeAsStringSync('.dart_tool/\nbuild/\n');
    await commit('chore: Library');
    manager = ReleaseManager(
      f.app,
      provider: remote,
      execute: (dir, args, stop, log) async {
        if (fail) return 2;
        if (args.contains('--coverage')) {
          Directory('${dir.path}/coverage').createSync();
          File('${dir.path}/coverage/lcov.info')
              .writeAsStringSync('SF:lib/main.dart\nDA:1,1\nend_of_record\n');
        }
        if (args.first == 'build') {
          Directory('${dir.path}/build/web').createSync(recursive: true);
          File('${dir.path}/build/web/index.html').writeAsStringSync('demo');
        }
        return 0;
      },
    );
    addTearDown(manager.close);
  });
  Future<RowData> call(
    String action, [
    RowData extra = const {},
    RowData who = admin,
  ]) =>
      manager.handle({'action': action, 'key': key, ...extra}, () async => who);
  Future<RowData> plan() async => (await call('releasePlan'))['plan'];
  Future<RowData> build() async {
    final info = await plan();
    await call('releaseBuild', {
      'fingerprint': info['fingerprint'],
      'target': 'web',
      'offline': true,
    });
    await manager.running;
    return remote.job = manager.job;
  }

  RowData confirmation(RowData job) => {
    'checks': ['notes', 'artifact', 'approval'],
    'sha256': job['sha256'],
    'id': job['id'],
    'confirm': '${job["repository"]}@${job["tag"]}',
    'notes': job['notes'],
  };

  test(
    'merged tag to conventional change, explicit version update and dirty tree',
    () async {
      await f.git(['tag', 'v1.0.0']);
      File('${f.dir.path}/CHANGELOG.md').writeAsStringSync('Demo');
      await commit('feat(search): Filter');
      final info = await plan();
      expect(info['suggested'], '1.1.0+5');
      expect(info['notes'], '## Functions\n- feat(search): Filter');
      await expectLater(
        call('releaseBuild', {
          'fingerprint': info['fingerprint'],
          'target': 'web',
        }),
        code('version'),
      );
      await expectLater(
        call('releaseVersion', {'fingerprint': 'other'}),
        code('changed'),
      );
      await call('releaseVersion', {'fingerprint': info['fingerprint']});
      expect(spec.readAsStringSync(), contains('version: 1.1.0+5 # keep'));
      expect((await call('releasePlan'))['issue'], 'dirty');
      await commit('chore: Version');
      expect((await plan())['version'], '1.1.0+5');
    },
  );

  test(
    'staged web output, session, checksum, record scope and HTTP download',
    () async {
      final job = await build();
      expect(job['state'], 'ready', reason: jsonEncode(job));
      expect(job['passed'], ['syncLock', 'analyze', 'coverage', 'releaseWeb']);
      final file = await manager.artifact(job['id'], admin);
      expect(
        ZipDecoder().decodeBytes(file.readAsBytesSync()).first.name,
        'index.html',
      );
      expect(Directory('${f.dir.path}/build').existsSync(), isFalse);
      await expectLater(
        call('releaseStatus', {'id': job['id']}, {...admin, 'sid': 7}),
        code('invalid'),
      );
      await expectLater(
        call('releasePublish', {...confirmation(job), 'checks': []}),
        code('approval'),
      );
      await expectLater(
        call('releasePublish', {...confirmation(job), 'sha256': 'other'}),
        code('approval'),
      );
      await expectLater(
        manager.artifact(job['id'], {'role': 'viewer'}),
        throwsA(isA<Denied>()),
      );
      await f.app.access.bootstrap('tester', 'local-test-password');
      final session = await f.app.access.login({
        'name': 'tester',
        'password': 'local-test-password',
      });
      Future<Response> get(String id, {bool signed = true}) async =>
          f.app.handler(8765)(
            Request(
              'GET',
              Uri.parse('http://127.0.0.1:8765/api/release-build/$id'),
              headers: {
                'host': '127.0.0.1:8765',
                if (signed) 'cookie': 'factory_8765=${session.token}',
              },
            ),
          );
      expect((await get(job['id'], signed: false)).statusCode, 403);
      final download = await get(job['id']);
      expect(download.statusCode, 200);
      expect(download.headers['content-disposition'], contains(job['file']));
      expect(
        await download.read().expand((v) => v).toList(),
        file.readAsBytesSync(),
      );
      Future<String> automate() async {
        final body = jsonEncode({
          'action': 'run',
          'project': key,
          'job': 'release',
        });
        final response = await f.app.handler(8765)(
          Request(
            'POST',
            Uri.parse('http://127.0.0.1:8765/api/automation'),
            headers: {
              'host': '127.0.0.1:8765',
              'origin': 'http://127.0.0.1:8765',
              'cookie': 'factory_8765=${session.token}',
              'content-type': 'application/json',
              'content-length': '${utf8.encode(body).length}',
            },
            body: body,
          ),
        );
        expect(response.statusCode, 200);
        final row = jsonDecode(await response.readAsString())['runs'].first;
        return row['status'];
      }

      expect(await automate(), 'review');
      file.writeAsStringSync('changed');
      expect(await automate(), 'error');
      expect((await get(job['id'])).statusCode, 403);
      await expectLater(
        call('releasePublish', confirmation(job)),
        code('artifact'),
      );
      expect(remote.patches, 0);
    },
  );

  test('a supplied release fingerprint must match the ready build', () async {
    final job = await build();
    for (final stale in ['another', '', null]) {
      await expectLater(
        call('releasePublish', {...confirmation(job), 'fingerprint': stale}),
        code('approval'),
      );
      expect(manager.running, isNull);
      expect(remote.refs, 0);
      expect(remote.patches, 0);
    }
    await call('releasePublish', {
      ...confirmation(job),
      'fingerprint': job['fingerprint'],
    });
    await manager.running;
    expect(manager.job['state'], 'published');
    expect(remote.refs, 1);
  });

  test('simulated publish verifies the draft, uploaded hash and immutable tag exactly once', () async {
    final job = await build();
    expect(job['state'], 'ready', reason: jsonEncode(job));
    await call('releasePublish', confirmation(job));
    await manager.running;
    expect(manager.job['state'], 'published', reason: jsonEncode(manager.job));
    expect(remote.patches, 1);
    expect(remote.refs, 1);
    await expectLater(
      call('releasePublish', confirmation(job)),
      code('approval'),
    );
  });
  test(
    'existing tag, changed upload or wrong owner never creates a ref',
    () async {
      final job = await build();
      final file = await manager.artifact(job['id'], admin);
      Future<String> attempt() => publishRelease(
        remote,
        job,
        file,
        'notes',
        (_, [__ = const {}]) {},
        () async {},
      );
      remote.collision = true;
      await expectLater(attempt(), code('tagExists'));
      remote.collision = false;
      remote.wrongDigest = true;
      await expectLater(attempt(), code('draftMismatch'));
      remote.wrongOwner = true;
      await expectLater(attempt(), code('owner'));
      expect(remote.refs, 0);
      expect(remote.patches, 0);
    },
  );
  test(
    'failed checks and restricted roles block builds and publication',
    () async {
      fail = true;
      final job = await build();
      expect(job['state'], 'failed');
      expect(job['error'], 'failed');
      await expectLater(
        call('releaseList', {}, {'role': 'operator'}),
        throwsA(isA<Denied>()),
      );
      await expectLater(
        call('releasePublish', confirmation(job)),
        code('approval'),
      );
      expect(manager.history(key).single['state'], 'failed');
    },
  );
  test(
    'offline Flutter web release and proof verification',
    () async {
      manager = f.app.releases;
      f.lockfile.deleteSync();
      final proc = await Process.run('flutter', [
        '--suppress-analytics',
        'pub',
        'get',
        '--offline',
      ], workingDirectory: f.dir.path);
      expect(proc.exitCode, 0, reason: proc.stderr);
      await commit('chore: lock');
      final job = await build();
      expect(job['state'], 'ready', reason: jsonEncode(job));
      final file = await manager.artifact(job['id'], admin);
      expect(
        ZipDecoder()
            .decodeBytes(file.readAsBytesSync())
            .findFile('main.dart.js'),
        isNotNull,
      );
      final proof = jsonDecode(
        File('${file.parent.path}/proof.json').readAsStringSync(),
      );
      await verifyArtifact(proof, file, job['head']);
      expect(proof['schema'], 'factory.artifact.v2');
      expect(
        proof['tools']['dartRuntimeVersion'],
        Platform.version.split(' ').first,
      );
      expect(proof['tools'].containsKey('python'), isFalse);
      expect(Directory('${f.dir.path}/build').existsSync(), isFalse);
    },
    skip: Platform.environment['FACTORY_RELEASE_TEST'] != '1',
    timeout: Timeout(Duration(minutes: 5)),
  );
}
