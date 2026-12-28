import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  const key = 'demonested';
  const admin = <String, dynamic>{'sid': 1, 'role': 'admin'};
  late Directory state, base, root, folder;
  late Dashboard app;
  late DesktopCheckouts links;
  late File spec;
  late List<List<String>> opened;
  Future<void> git(List<String> args) async {
    final result = await Process.run('git', ['-C', root.path, ...args]);
    expect(result.exitCode, 0, reason: result.stderr);
  }

  Future<RowData> call(String action, [RowData data = const {}]) async {
    final result = await links.handle({
      'action': action,
      ...data,
    }, () async => admin);
    if (result['running'] == false) return result;
    await links.scanning;
    return links.handle({'action': 'status'}, () async => admin);
  }

  Matcher blocked(String code) =>
      throwsA(isA<CheckFailure>().having((e) => e.code, 'reason', code));
  Future<void> editor(String name, Directory dir, EditorLocation? point) async {
    opened.add([name, ...editorArguments(name, dir, point)]);
  }

  setUp(() async {
    base = Directory(
      Directory.systemTemp
          .createTempSync('desktop links ')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => base.delete(recursive: true));
    state = Directory(p.join(base.path, 'profile'));
    root = Directory(p.join(base.path, 'My projects', 'Copy'));
    folder = Directory(p.join(root.path, 'app'))..createSync(recursive: true);
    spec = File(p.join(folder.path, 'pubspec.yaml'))
      ..writeAsStringSync(
        'name: demonested\ndependencies:\n  flutter: {sdk: flutter}\n',
      );
    await git(['init', '-b', 'feature/start']);
    await git([
      'remote',
      'add',
      'origin',
      'git@github.com:sample_apps/demonested.git',
    ]);
    await git(['add', 'app']);
    // Runners have no global identity, and later tests commit as well.
    await git(['config', 'user.name', 'Test']);
    await git(['config', 'user.email', 'test@example.com']);
    await git(['commit', '-qm', 'init']);
    app = await Dashboard.open(Directory('../..'), state, desktopMode: true);
    addTearDown(app.close);
    opened = [];
    links = DesktopCheckouts(app, editor: editor);
    addTearDown(links.close);
  });
  test(
    'bounded discovery, no external filters, detached dirty nested package',
    () async {
      final index = File(p.join(root.path, '.git', 'index'));
      final stamp = index.lastModifiedSync();
      final result = await call('scan', {'path': base.path});
      expect(result['links'], isEmpty);
      final row = result['rows'].single;
      expect(row['key'], key);
      expect(row['branch'], 'feature/start');
      expect(row['directory'], folder.path);
      expect(row['changes'], 0);
      expect(index.lastModifiedSync(), stamp);
      await git(['switch', '--detach']);
      await git(['config', 'filter.demo.clean', 'touch ran']);
      File(p.join(root.path, '.gitattributes'))
          .writeAsStringSync('*.yaml filter=demo\n');
      spec.writeAsStringSync('# dirty\n', mode: FileMode.append);
      final next = (await call('scan', {'path': root.path}))['rows'].single;
      expect(next['changes'], 2);
      expect(next['branch'], startsWith('HEAD · '));
      expect(File(p.join(root.path, 'ran')).existsSync(), isFalse);
    },
  );
  test(
    'retain mappings on refresh and refuse remote changes before opening',
    () async {
      await call('link', {'key': key, 'path': root.path});
      links = DesktopCheckouts(app, editor: editor);
      addTearDown(links.close);
      expect((await call('refresh'))['rows'].single['key'], key);
      final payload = {'key': key, 'editor': 'Cursor.exe'};
      await call('open', payload);
      expect(opened.single, ['Cursor.exe', folder.path]);
      await expectLater(
        call('open', {'key': key, 'editor': 'cmd.exe'}),
        blocked('editor'),
      );
      await git([
        'remote',
        'set-url',
        'origin',
        'https://secret@github.com/someone/demonested',
      ]);
      final result = await call('refresh');
      expect(result['rows'].single['error'], 'origin');
      expect(jsonEncode(result), isNot(contains('secret')));
      await expectLater(call('open', payload), blocked('origin'));
      expect(opened, hasLength(1));
      expect((await call('unlink', {'key': key}))['links'], isEmpty);
      expect(spec.existsSync(), isTrue);
    },
  );
  test('missing checkout retains its link and scan output belongs to the requesting session', () async {
    await call('link', {'key': key, 'path': root.path});
    root.renameSync(p.join(base.path, 'moved'));
    final result = await call('refresh');
    expect(result['links'][key], root.path);
    expect(result['rows'].single['error'], 'missing');
    final other = await links.handle({
      'action': 'status',
    }, () async => {...admin, 'sid': 2});
    expect(other['rows'], isEmpty);
    expect(other['failure'], isNull);
  });
  test(
    'mismatched project and missing or wrong manifest cannot be linked',
    () async {
      await expectLater(
        call('link', {'key': 'demomeals', 'path': root.path}),
        blocked('origin'),
      );
      spec.writeAsStringSync(
        'name: other\ndependencies:\n  flutter: {sdk: flutter}\n',
      );
      await expectLater(
        call('link', {'key': key, 'path': root.path}),
        blocked('manifest'),
      );
      spec.deleteSync();
      expect(
        (await call('scan', {'path': root.path}))['rows'].single['error'],
        'manifest',
      );
      expect(app.links(), isEmpty);
    },
  );
  test(
    'remote push override and a revoked session both prevent link writes',
    () async {
      final req = {'key': key, 'path': root.path};
      await git([
        'remote',
        'set-url',
        '--push',
        'origin',
        'https://github.com/other/project',
      ]);
      await expectLater(call('link', req), blocked('origin'));
      await git(['config', '--unset', 'remote.origin.pushurl']);
      var count = 0;
      await expectLater(
        links.handle({
          'action': 'link',
          ...req,
        }, () async => ++count == 1 ? admin : {...admin, 'role': 'viewer'}),
        throwsA(isA<Denied>()),
      );
      expect(app.links(), isEmpty);
    },
  );
  test('only administrators on the desktop transport may scan', () async {
    await expectLater(
      links.handle({
        'action': 'refresh',
      }, () async => {...admin, 'role': 'viewer'}),
      throwsA(isA<Denied>()),
    );
    for (final port in [0, 8765]) {
      final host = '127.0.0.1:$port';
      final reply = await app.handler(port)(
        Request(
          'POST',
          Uri.parse('http://$host/api/checkouts'),
          body: '{}',
          headers: {
            'host': host,
            'origin': 'http://$host',
            'content-type': 'application/json',
            'content-length': '2',
          },
        ),
      );
      expect(reply.statusCode, port == 0 ? 401 : 404);
    }
    final start = await links.handle({
      'action': 'scan',
      'path': base.path,
    }, () async => admin);
    expect(start['running'], true);
    await expectLater(
      links.handle({'action': 'status'}, () async => {...admin, 'sid': 20}),
      blocked('busy'),
    );
    await call('cancel');
  });
  test(
    'editor file and location come from the retained check, never the request',
    () async {
      await call('link', {'key': key, 'path': root.path});
      final file = File(p.join(folder.path, 'lib', 'code.dart'))
        ..createSync(recursive: true);
      final checks = FlutterChecks(
        app,
        editor: editor,
        execute: (dir, args, stop, log) async {
          log(
            'info • redundant • lib/code.dart:3:8 • unnecessary_this\n',
            isError: false,
          );
          return 1;
        },
      );
      addTearDown(checks.close);
      final id = await checks.start(key, 'analyze', folder.path);
      await checks.running;
      final req = {
        'key': key,
        'directory': folder.path,
        'action': 'source',
        'point': 0,
        'selected': id,
        'index': 0,
        'file': 'outside',
        'line': 1000,
      };
      for (final name in ['Cursor.exe', 'idea64.exe']) {
        expect(
          await checks.handle({...req, 'editor': name}, () async => admin),
          {'ok': true},
        );
      }
      expect(opened, [
        ['Cursor.exe', '--goto', '${file.path}:3:8'],
        ['idea64.exe', '--line', '3', '--column', '8', file.path],
      ]);
      await expectLater(
        checks.handle({...req, 'editor': 'evil.exe'}, () async => admin),
        blocked('editor'),
      );
      file.deleteSync();
      await expectLater(
        checks.handle({...req, 'editor': 'Cursor.exe'}, () async => admin),
        blocked('changed'),
      );
    },
  );

  group('web', () {
    late Dashboard web;
    late DesktopCheckouts folders;
    Future<RowData> send(String action, [RowData data = const {}]) =>
        folders.handle({'action': action, ...data}, () async => admin);
    Future<void> openWeb({File? config}) async {
      web = await Dashboard.open(
        Directory('../..'),
        Directory(p.join(base.path, 'web profile')),
        webCheckoutConfig: config,
      );
      folders = DesktopCheckouts(web, editor: editor);
    }

    test(
      'connect a folder, keep it after a restart and disconnect it',
      () async {
        await openWeb();
        await send('scan', {'path': p.join(base.path, 'My projects')});
        await folders.scanning;
        final found = await send('status');
        expect(found['rows'].single['key'], key);
        expect(found['tools'], isFalse);
        await send('link', {'key': key, 'path': root.path});
        expect(web.links(), {key: root.path});
        expect(await web.checkoutHead(key), isNotNull);
        expect((await web.inspectFlutter(key))['branch'], 'feature/start');
        await web.close();
        await openWeb();
        addTearDown(web.close);
        expect(web.links(), {key: root.path});
        await expectLater(
          send('open', {'key': key, 'editor': 'Cursor.exe'}),
          throwsA(isA<Denied>()),
        );
        expect(opened, isEmpty);
        await send('unlink', {'key': key});
        expect(web.links(), isEmpty);
        expect(await web.checkoutHead(key), isNull);
        expect(spec.existsSync(), isTrue);
      },
    );

    group('clone', () {
      late Directory target;
      late List<List<String>> flutter;
      Future<void> openClone({
        Map<String, String> extra = const {},
        Map<String, String>? config,
      }) async {
        await openWeb();
        addTearDown(web.close);
        folders = DesktopCheckouts(
          web,
          cloneConfig:
              config ??
              {
                'url.${base.path}/remote/.insteadOf':
                    'https://github.com/sample_apps/',
                'protocol.file.allow': 'always',
                ...extra,
              },
        );
      }

      setUp(() async {
        flutter = [];
        target = Directory(p.join(base.path, 'New projects'))..createSync();
        Directory(p.join(base.path, 'remote')).createSync();
        await git([
          'clone',
          '--bare',
          '.',
          p.join(base.path, 'remote', 'demonested.git'),
        ]);
      });

      Future<RowData> finish() async {
        await folders.scanning;
        return send('status');
      }

      test('fetch a project, keep GitHub as origin and connect it', () async {
        await openClone();
        final start = await send('clone', {'key': key, 'path': target.path});
        expect(start['running'], isTrue);
        expect(start['clone'], containsPair('step', 'clone'));
        final done = await finish();
        final path = p.join(target.path, 'demonested');
        expect(done['failure'], isNull);
        expect(done['links'], {key: path});
        expect(done['rows'].single, containsPair('changes', 0));
        expect(done['clone'], isNull);
        expect(await web.checkoutHead(key), isNotNull);
        expect(target.listSync(), hasLength(1));
        final config = File(p.join(path, '.git', 'config')).readAsStringSync();
        expect(config, contains('https://github.com/sample_apps/demonested'));
        expect(config, isNot(contains('extraHeader')));
        expect(Directory(p.join(path, '.git', 'hooks')).existsSync(), isFalse);
        // Web tools are off, so no Flutter command ran.
        expect(flutter, isEmpty);
        await expectLater(
          send('clone', {'key': key, 'path': target.path}),
          blocked('linked'),
        );
      });

      test('install packages where Flutter checks are allowed', () async {
        await app.close();
        app = await Dashboard.open(
          Directory('../..'),
          state,
          desktopMode: true,
          checkFactory: (app) => FlutterChecks(
            app,
            execute: (dir, args, stop, log) async {
              flutter.add([p.basename(dir.path), ...args]);
              return 1;
            },
          ),
        );
        folders = DesktopCheckouts(
          app,
          cloneConfig: {
            'url.${base.path}/remote/.insteadOf':
                'https://github.com/sample_apps/',
            'protocol.file.allow': 'always',
          },
        );
        await send('clone', {'key': key, 'path': target.path});
        final done = await finish();
        expect(flutter, [
          ['app', 'pub', 'get', '--no-example'],
        ]);
        expect(done['failure'], 'packages');
        expect(done['links'], contains(key));
      });

      test('leave nothing behind after a failure', () async {
        for (final (config, code) in [
          (<String, String>{}, 'manifest'),
          ({'protocol.file.allow': 'never'}, 'clone'),
        ]) {
          if (code == 'manifest') {
            spec.writeAsStringSync('name: other\n');
            await git(['commit', '-qam', 'rename']);
            await git([
              'push',
              '-q',
              p.join(base.path, 'remote', 'demonested.git'),
              'HEAD',
            ]);
          }
          await openClone(extra: config);
          await send('clone', {'key': key, 'path': target.path});
          final done = await finish();
          expect(done['failure'], code);
          expect(done['links'], isEmpty);
          expect(target.listSync(), isEmpty);
          await web.close();
        }
      });

      test('cancel, lost session and shutdown stop the clone', () async {
        // This server accepts the connection and never answers.
        final silent = await ServerSocket.bind('127.0.0.1', 0);
        addTearDown(silent.close);
        await openClone(
          config: {
            'url.http://127.0.0.1:${silent.port}/.insteadOf':
                'https://github.com/',
            'protocol.http.allow': 'always',
          },
        );
        await send('clone', {'key': key, 'path': target.path});
        await silent.first.timeout(const Duration(seconds: 10));
        await expectLater(
          folders.handle({
            'action': 'refresh',
          }, () async => {'sid': 2, 'role': 'admin'}),
          blocked('busy'),
        );
        await send('cancel');
        await folders.scanning!.timeout(const Duration(seconds: 10));
        expect((await finish())['failure'], 'cancelled');
        expect(target.listSync(), isEmpty);

        await send('clone', {'key': key, 'path': target.path});
        await folders.close().timeout(const Duration(seconds: 10));
        expect(target.listSync(), isEmpty);

        await openClone();
        var asked = 0;
        await folders.handle({
          'action': 'clone',
          'key': key,
          'path': target.path,
        }, () async => ++asked > 2 ? throw const Denied(401, 'login') : admin);
        expect((await finish())['failure'], 'login');
        expect(target.listSync(), isEmpty);
        expect(web.links(), isEmpty);
      });

      test('refuse other people, taken names and unknown projects', () async {
        await openClone();
        final data = {'action': 'clone', 'key': key, 'path': target.path};
        for (final role in ['viewer', 'developer'])
          await expectLater(
            folders.handle(data, () async => {'sid': 3, 'role': role}),
            throwsA(isA<Denied>()),
          );
        final taken = File(p.join(target.path, 'demonested'))
          ..writeAsStringSync('mine');
        await expectLater(send('clone', data), blocked('exists'));
        expect(taken.readAsStringSync(), 'mine');
        for (final (change, code) in [
          ({'key': 'unknown'}, 'invalid'),
          ({'path': 'relative'}, 'missing'),
          ({'path': p.join(base.path, 'nowhere')}, 'missing'),
          ({'key': 'softwarefactory'}, 'origin'),
        ])
          await expectLater(send('clone', {...data, ...change}), blocked(code));
      });
    }, skip: Platform.isWindows ? 'Uses a local Git remote' : false);

    test('the token stays in the environment of one command', () {
      final env = cloneEnvironment({
        'PATH': '/bin',
        'GIT_DIR': '/elsewhere',
        'GH_TOKEN': 'other',
        'FACTORY_WEB_TOOLS': '1',
      }, authorization: 'Basic synthetic');
      expect(env.keys, isNot(contains('GIT_DIR')));
      expect(env.keys, isNot(contains('GH_TOKEN')));
      final settings = {
        for (var i = 0; i < int.parse(env['GIT_CONFIG_COUNT']!); i++)
          env['GIT_CONFIG_KEY_$i']!: env['GIT_CONFIG_VALUE_$i']!,
      };
      expect(
        settings['http.https://github.com/.extraHeader'],
        'Authorization: Basic synthetic',
      );
      expect(settings['credential.helper'], isEmpty);
      expect(settings['protocol.allow'], 'never');
    });

    test('explain Git failures without repeating its output', () {
      for (final (text, code) in [
        ('remote: Repository not found.', 'access'),
        ("fatal: could not read Username for 'https://github.com'", 'access'),
        ('fatal: Could not resolve host: github.com', 'network'),
        ('fatal: write error: No space left on device', 'space'),
        ("could not create work tree dir 'x': Permission denied", 'write'),
        ('something new', 'clone'),
      ])
        expect(cloneProblem(text), code, reason: text);
    });

    test('desktop and web never read each other', () async {
      await call('link', {'key': key, 'path': root.path});
      await app.close();
      web = await Dashboard.open(Directory('../..'), state);
      folders = DesktopCheckouts(web);
      addTearDown(web.close);
      expect(web.links(), isEmpty);
      expect(await web.checkoutHead(key), isNull);
      expect((await send('status'))['links'], isEmpty);
    });

    test('folders set by the operator cannot be changed or browsed', () async {
      final config = File(p.join(base.path, 'links.json'))
        ..writeAsStringSync(jsonEncode({key: root.path}));
      await openWeb(config: config);
      // Close whichever instance is open. Windows keeps its files locked.
      addTearDown(() => web.close());
      for (final action in ['browse', 'scan', 'link', 'unlink', 'refresh']) {
        await expectLater(
          send(action, {'key': key, 'path': base.path}),
          blocked('managed'),
        );
      }
      expect(web.links(), {key: root.path});
      config.writeAsStringSync('{}');
      await web.close();
      await openWeb(config: config);
      await expectLater(send('scan', {'path': base.path}), blocked('managed'));
    });

    test(
      'keep folders of projects that are missing from the catalog',
      () async {
        await openWeb();
        addTearDown(web.close);
        final file = File(p.join(web.db.file.parent.path, 'web-checkouts.json'))
          ..writeAsStringSync(jsonEncode({'private-notes': base.path}));
        expect(web.links(), isEmpty);
        await send('link', {'key': key, 'path': root.path});
        expect(jsonDecode(file.readAsStringSync()), {
          'private-notes': base.path,
          key: root.path,
        });
        expect(web.links(), {key: root.path});
      },
    );

    test('a damaged list is reported and does not block the board', () async {
      await openWeb();
      addTearDown(web.close);
      final file = File(p.join(web.db.file.parent.path, 'web-checkouts.json'));
      for (final text in ['{', '{"demonested": "relative"}']) {
        file.writeAsStringSync(text);
        await expectLater(send('refresh'), blocked('storage'));
        final snapshot = await web.db.transaction(
          () => web.snapshotFor({'id': 1, 'name': 'admin', ...admin}),
        );
        expect(snapshot['monitorAlerts'], isEmpty);
        expect(file.readAsStringSync(), text);
      }
    });

    test(
      'browse shows folder names only and requires an administrator',
      () async {
        await openWeb();
        addTearDown(web.close);
        Directory(p.join(base.path, '.hidden')).createSync();
        File(p.join(base.path, 'secret.txt')).writeAsStringSync('private');
        if (!Platform.isWindows)
          Link(p.join(base.path, 'elsewhere')).createSync('/');
        final result = await send('browse', {'path': base.path});
        expect(result['folders'].map((row) => row['name']), [
          'My projects',
          'profile',
          'web profile',
        ]);
        expect(result['parent'], base.parent.path);
        expect((await send('browse'))['path'], isNotEmpty);
        for (final path in ['relative', p.join(base.path, 'secret.txt')]) {
          await expectLater(send('browse', {'path': path}), blocked('missing'));
        }
        for (final role in ['viewer', 'developer', 'operator']) {
          await expectLater(
            folders.handle({
              'action': 'browse',
            }, () async => {...admin, 'role': role}),
            throwsA(isA<Denied>()),
          );
        }
        var count = 0;
        await expectLater(
          folders.handle({
            'action': 'browse',
          }, () async => ++count == 1 ? admin : {...admin, 'role': 'viewer'}),
          throwsA(isA<Denied>()),
        );
      },
    );

    test('the web route needs a session and the own origin', () async {
      await openWeb();
      addTearDown(web.close);
      for (final (origin, status) in [
        ('http://127.0.0.1:8765', 401),
        ('https://example.com', 403),
      ]) {
        final reply = await web.handler(8765)(
          Request(
            'POST',
            Uri.parse('http://127.0.0.1:8765/api/checkouts'),
            body: '{}',
            headers: {
              'host': '127.0.0.1:8765',
              'origin': origin,
              'content-type': 'application/json',
              'content-length': '2',
            },
          ),
        );
        expect(reply.statusCode, status);
      }
    });
  });
}
