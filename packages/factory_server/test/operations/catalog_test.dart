import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:factory_server/desktop_provider.dart';
import 'package:factory_server/github_catalog.dart';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

RowData repo(int id, [String name = 'demomeals']) => {
  'id': id,
  'owner': {'login': 'sample_apps'},
  'fork': false,
  'private': true,
  'default_branch': 'main',
  'name': name,
  'pushed_at': 'today',
};

class Fake extends DesktopClient {
  Fake(this.items);
  List<RowData> items;
  final calls = <String>[];
  String? failure;
  String owner = 'sample_apps';
  String manifest = 'name: demo\ndependencies: {flutter: {sdk: flutter}}\n';
  bool app = true;
  @override
  Future<dynamic> api(String path, [Map? graph]) async {
    calls.add(path);
    if (path == 'user') return {'login': owner};
    if (path.startsWith('user/repos?')) {
      final start = (int.parse(path.split('=').last) - 1) * 100;
      return items.skip(start).take(100).toList();
    }
    if (failure != null) throw ProviderProblem(failure!);
    if (path.contains('/trees/'))
      return {
        'truncated': false,
        'tree': [
          for (final name in [
            'examples/pubspec.yaml',
            'app/pubspec.yaml',
            if (app) 'app/lib/main.dart',
          ])
            {'path': name, 'type': 'blob', 'sha': 'a' * 40},
          {
            'path': 'pubspec.yaml',
            'mode': '120000',
            'type': 'blob',
            'sha': 'b' * 40,
          },
        ],
      };
    if (path.contains('/blobs/'))
      return {
        'sha': 'a' * 40,
        'encoding': 'base64',
        'content': base64Encode(utf8.encode(manifest)),
      };
    throw StateError('Unexpected resource');
  }
}

class MemoryVault implements TokenStore {
  String? value;
  @override
  void delete() {
    value = null;
  }

  @override
  void save(String value) {
    this.value = value;
  }

  @override
  String? read() => value;
}

void main() {
  test('fixed seed IDs, page through owner repositories, reject duplicates, forks and other owners', () async {
    final ids = repositoryIds(Directory('../..'));
    expect(ids.values.toSet(), hasLength(ids.length));
    expect(ids.keys, ['softwarefactory']);
    final client = Fake([
      for (var i = 1; i <= 100; i++) {...repo(i), 'fork': true},
      {
        ...repo(101),
        'owner': {'login': 'foreign'},
      },
      repo(102),
    ]);
    expect(await ownerProjects(client), [repo(102)]);
    expect(client.calls, hasLength(3));
    client.items.add(repo(102));
    await expectLater(ownerProjects(client), throwsA(isA<ProviderProblem>()));
    client.owner = 'foreign';
    expect((await ownerProjects(client)).single['id'], 101);
    client.owner = 'sample_apps';
    client.items = [
      for (final (i, push) in [true, false].indexed)
        {
          ...repo(200 + i),
          'owner': {'login': 'studio', 'type': 'Organization'},
          'permissions': {'push': push},
        },
    ];
    expect((await ownerProjects(client)).single['id'], 200);
    client.owner = '../invalid';
    await expectLater(
      ownerProjects(client),
      throwsA(isA<ProviderProblem>().having((e) => e.code, 'reason', 'owner')),
    );
  });
  test(
    'rename, name reuse, missing repositories and signature cache',
    () async {
      final client = Fake([repo(1)]);
      var state = await reconcileGithub(client, {}, {}, (_, _) {});
      expect(state.counts['added'], 1);
      expect(state.projects['demomeals']!['directory'], 'app');
      expect(state.projects['demomeals']!['private'], true);
      Future<void> sync() async {
        state = await reconcileGithub(
          client,
          state.projects,
          state.cache,
          (_, _) {},
        );
      }

      client.calls.clear();
      await sync();
      expect(client.calls, hasLength(2));
      client.items = [repo(1, 'MealsNew'), repo(2)];
      await sync();
      expect(state.counts['renamed'], 1);
      expect(
        state.projects['demomeals']!['repository'],
        'sample_apps/MealsNew',
      );
      expect(state.projects['gh-2']!['id'], 2);
      client.items = [
        {...repo(2), 'fork': true},
      ];
      await sync();
      expect(state.counts['missing'], 2);
      expect(state.projects['demomeals']!['available'], false);
    },
  );
  test(
    'read Flutter package, ignore Dart-only manifests and incomplete trees',
    () async {
      final client = Fake([repo(1)])..app = false;
      expect(
        (await inspectFlutterManifest(client, repo(1)))!['type'],
        'flutter-package',
      );
      client.manifest = 'name: other';
      expect(await inspectFlutterManifest(client, repo(1)), isNull);
      client.failure = 'truncated';
      final result = await reconcileGithub(client, {}, {}, (_, _) {});
      expect(result.counts['skipped'], 1);
      expect(result.projects, isEmpty);
    },
  );
  const challenge = {
    'verification_uri': deviceUrl,
    'user_code': 'ABCD-EFGH',
    'device_code': 'private',
    'interval': 5,
    'expires_in': 40,
  };
  test('device login validates issuer, client, polling deadlines, slowdown and expiry', () async {
    var now = 0, calls = 0;
    final flow = await DeviceLogin.begin(
      'Iv1.demoapp',
      now: () => now,
      send: (uri, form) async {
        expect(uri.host, 'github.com');
        if (calls++ == 0) return challenge;
        expect(form['device_code'], 'private');
        return calls == 2
            ? {'error': 'slow_down'}
            : {'access_token': 'example'};
      },
    );
    expect(await flow.poll(), isNull);
    expect(calls, 1);
    now = 5;
    expect(await flow.poll(), isNull);
    expect(flow.interval, 10);
    now = 14;
    expect(await flow.poll(), isNull);
    now = 15;
    expect(await flow.poll(), 'example');
    now = 40;
    await expectLater(flow.poll(), throwsA(isA<ProviderProblem>()));
    await expectLater(
      DeviceLogin.begin('invalid!'),
      throwsA(isA<ProviderProblem>()),
    );
    await expectLater(
      DeviceLogin.begin(
        'Iv1.demoapp',
        send: (_, _) async => {
          ...challenge,
          'verification_uri': 'https://example.invalid',
        },
      ),
      throwsA(isA<ProviderProblem>()),
    );
  });
  test(
    'credential vault is per profile and fails closed on other platforms',
    () {
      final state = Directory.systemTemp.createTempSync(
        'disposable credential ',
      );
      addTearDown(() => state.deleteSync(recursive: true));
      final vault = DesktopVault(state);
      expect(vault.target, startsWith('SoftwareFactory/GitHub/'));
      if (!Platform.isWindows) {
        expect(vault.read, throwsA(isA<ProviderProblem>()));
        return;
      }
      expect(vault.read(), isNull);
      try {
        vault.save('test-disposable-value');
        expect(DesktopVault(state).read(), 'test-disposable-value');
      } finally {
        vault.delete();
      }
      expect(vault.read(), isNull);
    },
  );
  group('local profile', () {
    const actor = <String, dynamic>{'role': 'admin', 'sid': 1, 'name': 'admin'};
    late Directory state;
    late Dashboard app;
    late DesktopGithub catalog;
    late Fake client;
    late MemoryVault vault;
    var now = 0;
    DesktopGithub load() => DesktopGithub(
      app,
      connect: (_) => client,
      vault: vault,
      begin: (id) => DeviceLogin.begin(
        id,
        now: () => now,
        send: (uri, form) async => uri.path.endsWith('/code')
            ? challenge
            : {'access_token': 'disposable-value'},
      ),
    );
    Future<RowData> call(
      String action, [
      RowData data = const {},
      RowData user = actor,
    ]) => catalog.handle({'action': action, ...data}, () async => user);
    setUp(() async {
      now = 0;
      state = Directory.systemTemp.createTempSync('catalog ');
      addTearDown(() => state.delete(recursive: true));
      app = await Dashboard.open(Directory('../..'), state, desktopMode: true);
      addTearDown(app.close);
      client = Fake([repo(123, 'Brand-New')]);
      vault = MemoryVault();
      catalog = load();
      addTearDown(catalog.close);
    });
    test(
      'preserve last complete catalog after failed refresh, keep board data',
      () async {
        await call('cli');
        await catalog.scanning;
        expect((await call('status'))['history'][0]['status'], 'ok');
        expect(app.access.projects, contains('brand-new'));
        await app.board.change({
          'project': 'brand-new',
          'title': 'Example',
        }, actor);
        client.failure = 'limited';
        client.items.single['pushed_at'] = 'tomorrow';
        await call('sync');
        await catalog.scanning;
        expect((await call('status'))['history'][0]['status'], 'limited');
        final restored = load();
        expect(restored.mode, 'cli');
        expect(app.board.projects['brand-new']!['available'], true);
        expect(
          (await app.board.read(actor))['tasks'].single['title'],
          'Example',
        );
        await restored.close();
      },
    );
    test(
      'session-bound polling and credentials never reach catalog or bridge',
      () async {
        await expectLater(
          call('status', {}, {...actor, 'role': 'viewer'}),
          throwsA(isA<Denied>()),
        );
        await call('begin', {'client': 'Iv1.demoapp'});
        final other = {...actor, 'sid': 2};
        expect(await call('status', {}, other), isNot(contains('code')));
        await expectLater(
          call('poll', {}, other),
          throwsA(isA<CheckFailure>()),
        );
        now = 6;
        final reply = await call('poll');
        await catalog.scanning;
        final view = await call('status');
        expect(vault.value, 'disposable-value');
        final public =
            jsonEncode([reply, view]) + catalog.file.readAsStringSync();
        expect(public, isNot(contains('disposable-value')));
        expect(public, isNot(contains('device_code')));
        await call('disconnect');
        expect(vault.value, isNull);
        expect(catalog.mode, 'off');
      },
    );
    test('cancel before publication discards completed results', () async {
      await call('cli');
      await catalog.scanning;
      final status = await call('cancel');
      expect(status['history'][0]['status'], 'cancelled');
      expect(app.board.projects, isNot(contains('brand-new')));
    });
    test('damaged cache is backed up without preventing local login', () async {
      catalog.file.writeAsStringSync('{broken');
      final restored = load();
      final reply = await restored.handle({
        'action': 'status',
      }, () async => actor);
      expect(reply['history'][0]['status'], 'damaged');
      expect(
        state
            .listSync()
            .whereType<File>()
            .singleWhere((v) => v.path.contains('github-damaged-'))
            .readAsStringSync(),
        '{broken',
      );
      expect(restored.mode, 'off');
      await restored.close();
    });
  });
}
