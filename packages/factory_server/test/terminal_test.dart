import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show QueryExecutor, QueryInterceptor;
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf_io.dart' as io;

// Hold just the final audit write, after the compiled child has exited.
// No sleeps or platform-specific guesses about the worker's lifetime.
class _PendingReceipt extends QueryInterceptor {
  final arrived = Completer<String>();
  final release = Completer<void>();

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (statement.startsWith('INSERT INTO audit(') &&
        args.length == 3 &&
        args[1] == 'cli.finish') {
      arrived.complete(args[2] as String);
      await release.future;
    }
    await super.runCustom(executor, statement, args);
  }
}

void main() {
  const key = 'demoexpenses';
  const user = {'name': 'tester', 'password': 'test password for storage'};
  late Directory state, root;
  late Dashboard app;
  late ProjectTerminal terminal;
  late RowData actor;
  late File binary;
  late Map<String, String> env;

  Future<void> git(List<String> args) async {
    final result = await Process.run('git', ['-C', root.path, ...args]);
    expect(result.exitCode, 0, reason: result.stderr);
  }

  Future<RowData> call(
    String op, {
    String? command,
    String? id,
    RowData? asUser,
  }) => terminal.handle({
    'op': op,
    'project': key,
    'command': command,
    'id': id,
  }, () async => asUser ?? actor);
  Future<RowData> wait(String id) async {
    for (var i = 0; i < 200; i++) {
      final result = await call('poll', id: id);
      if (result['state'] != 'running') return result;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    fail('CLI did not stop');
  }

  Future<RowData> run(String command) async =>
      wait((await call('start', command: command))['id']);

  test('catalog and arguments, trust and write gates', () {
    final policy = CliPolicy({});
    for (final cmd in policy.commands(key)) {
      final args = policy.parse(key, 'cli $cmd');
      expect(
        (describeCli(args)['arguments'] as List)
            .map((v) => v['value'])
            .join(' '),
        cmd,
      );
    }
    for (final cmd in [
      'cli info; ls',
      'cli info\npwd',
      'cli --project secret',
      'cmd',
      r'cli $(id)',
      'cli build apk',
      'check',
      'generate model user',
      'generate model user_ --dry-run',
      'deps why foo/bar',
    ]) {
      expect(() => policy.parse(key, cmd), throwsA(isA<Denied>()));
    }
    expect(
      describeCli(policy.parse(key, 'check --dry-run'))['effect'],
      'dry-run',
    );
    expect(
      describeCli(policy.parse(key, 'deps why http'))['arguments'].last['kind'],
      'package',
    );
    expect(cliVersion('cli 1.2.3\nextra'), isNull);
    expect(CliPolicy({'FACTORY_CLI_TRUSTED': key}).parse(key, 'check'), [
      'check',
    ]);
  });
  test(
    'partial lines, ANSI, private keys, credentials and oversized records',
    () {
      final rows = <String>[];
      final filter = CliOutput(rows.add);
      filter.add('pass\u001b[0mw');
      expect(rows, isEmpty);
      filter
        ..add('ord=hidden\n-----BEGIN PRIVATE KEY-----\nbody')
        ..add('\n-----END PRIVATE KEY-----\nhttps://user:pass@host/\n')
        ..add('x' * 70000)
        ..add('\nsafe')
        ..finish();
      expect(rows, [...List.filled(6, '[redacted]\n'), 'safe']);
    },
  );

  group('compiled CLI', () {
    setUpAll(() async {
      final dir = Directory.systemTemp.createTempSync('cli-binary-');
      addTearDown(() => dir.delete(recursive: true));
      binary = File('${dir.path}/cli test.exe');
      final compile = await Process.run(Platform.resolvedExecutable, [
        'compile',
        'exe',
        'test/fixtures/cli.dart',
        '-o',
        binary.path,
      ]);
      expect(compile.exitCode, 0, reason: '${compile.stdout}${compile.stderr}');
    });
    test('smoke runs the setup and generator through an isolated authenticated desktop session', () async {
      expect(await smokeCli(Directory('../..'), binary.absolute), {
        'version': 'cli 0.1.0',
        'project': 'factory_sample',
        'info': true,
        'dryRun': true,
        'preview': true,
        'applied': true,
      });
      expect(Directory('${binary.parent.path}/lib').existsSync(), false);
      await expectLater(
        smokeCli(Directory('../..'), File('relative')),
        throwsA(isA<Denied>()),
      );
      await expectLater(
        smokeCli(Directory('../..'), File('${binary.parent.path}/missing')),
        throwsA(isA<Denied>()),
      );
    });
    group('linked profile', () {
      setUp(() async {
        state = Directory.systemTemp.createTempSync('terminal-');
        addTearDown(() => state.delete(recursive: true));
        root = Directory('${state.path}/repo')..createSync();
        root = Directory(root.resolveSymbolicLinksSync());
        File('${root.path}/pubspec.yaml').writeAsStringSync(
          'name: $key\ndependencies:\n  flutter:\n    sdk: flutter\n',
        );
        await git(['init', '-b', 'main']);
        await git([
          'remote',
          'add',
          'origin',
          'https://github.com/sample_apps/$key.git',
        ]);
        await git(['add', '.']);
        await git([
          '-c',
          'user.name=Test',
          '-c',
          'user.email=test@example.invalid',
          'commit',
          '-m',
          'fixture',
        ]);
        File('${state.path}/checkouts.json')
            .writeAsStringSync(jsonEncode({key: root.path}));
        env = {
          ...Platform.environment,
          'FACTORY_CLI': binary.path,
          'FACTORY_SECRET': 'hidden',
          'FACTORY_CLI_WRITE': key,
          'FACTORY_CLI_SHA256': sha256
              .convert(binary.readAsBytesSync())
              .toString(),
        };
      });
      test(
        'HTTP CLI session ignores caller supplied cwd and executable',
        () async {
          final webState = Directory(p.join(state.path, 'web'));
          final web = await Dashboard.open(
            Directory('../..'),
            webState,
            webCheckoutConfig: File(p.join(state.path, 'checkouts.json')),
            terminalEnvironment: env,
          );
          addTearDown(web.close);
          await web.access.bootstrap(user['name']!, user['password']!);
          final listener = await HttpServer.bind(
            InternetAddress.loopbackIPv4,
            0,
          );
          addTearDown(() => listener.close(force: true));
          io.serveRequests(listener, web.handler(listener.port));
          final client = HttpClient()..findProxy = (_) => 'DIRECT';
          addTearDown(() => client.close(force: true));
          String? cookie, sid;
          Future<Map> post(String path, RowData data) async {
            final url = Uri.http('127.0.0.1:${listener.port}', '/api/$path');
            final req = await client.postUrl(url);
            req.followRedirects = false;
            req.headers.set('Origin', url.origin);
            req.headers.contentType = ContentType.json;
            if (cookie != null) {
              req.headers.set('Cookie', cookie!);
              req.headers.set('X-Factory-Session', sid!);
            }
            final bytes = utf8.encode(jsonEncode(data));
            req.contentLength = bytes.length;
            req.add(bytes);
            final res = await req.close();
            expect(res.statusCode, 200);
            final result =
                jsonDecode(await res.transform(utf8.decoder).join()) as Map;
            if (path == 'login') {
              cookie = res.headers.value('Set-Cookie')!.split(';').first;
              sid = result['sid'].toString();
            }
            return result;
          }

          await post('login', user);
          Future<Map> op(String action, [RowData data = const {}]) => post(
            'overview',
            {'action': 'cli', 'project': key, 'op': action, ...data},
          );
          expect((await op('list'))['projects'], contains(key));
          var job = await op('start', {
            'command': 'cli info',
            'cwd': webState.path,
            'executable': 'untrusted-tool',
          });
          for (var i = 0; i < 200 && job['state'] == 'running'; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            job = await op('poll', {'id': job['id']});
          }
          expect(job['state'], 'passed');
          expect(job['output'].replaceAll('\r', ''), 'repo\n[redacted]\n');
        },
      );
      test('receipt recovery excludes foreign actors, projects and malformed targets', () async {
        final first = await Dashboard.open(
          Directory('../..'),
          state,
          desktopMode: true,
        );
        final id = 'a' * 32;
        try {
          await first.access.bootstrap(user['name']!, user['password']!);
          for (final row in [
            ('tester', '$key/$id/passed/0'),
            ('someone', '$key/$id/failed/1'),
            ('tester', '${key}2/$id/failed/1'),
            ('tester', '$key/secret/failed/1'),
            ('tester', '$key/$id/failed/1/more'),
            ('tester', '$key/$id/unknown/0'),
            ('tester', '$key/$id/failed/secret'),
          ]) {
            await first.db.customStatement(
              "INSERT INTO audit(actor,action,target,created) VALUES(?,'cli.finish',?,'now')",
              [row.$1, row.$2],
            );
          }
        } finally {
          await first.close();
        }
        app = await Dashboard.open(
          Directory('../..'),
          state,
          desktopMode: true,
        );
        addTearDown(app.close);
        final login = await app.access.login(user);
        actor = await app.access.current(login.token, null);
        terminal = ProjectTerminal(app, environment: env);
        addTearDown(terminal.close);
        expect((await call('list'))['receipts'], [
          {'project': key, 'id': id, 'state': 'passed', 'code': 0, 'at': 'now'},
        ]);
        await expectLater(
          call('list', asUser: {...actor, 'name': 'unknown'}),
          throwsA(isA<Denied>()),
        );
      });
      group('private desktop', () {
        setUp(() async {
          app = await Dashboard.open(
            Directory('../..'),
            state,
            desktopMode: true,
          );
          addTearDown(app.close);
          await app.access.bootstrap(user['name']!, user['password']!);
          final login = await app.access.login(user);
          actor = await app.access.current(login.token, null);
          terminal = ProjectTerminal(app, environment: env);
          addTearDown(terminal.close);
        });
        test('readiness verifies the binary and origin separately without starting jobs', () async {
          env['FACTORY_CLI_TRUSTED'] = 'other';
          Future<RowData> inspect() async {
            final row = await call('list');
            expect(row['jobs'], isEmpty);
            expect(jsonEncode(row), isNot(contains(root.path)));
            return row['readiness'];
          }

          final initial = await inspect();
          expect(initial['ready'], isTrue);
          expect(initial['write'], isTrue);
          expect(initial['checks'], isFalse);
          env['FACTORY_CLI'] = '';
          final missing = await inspect();
          expect(missing['verified'], isTrue);
          expect(missing['ready'], isFalse);
          env['FACTORY_CLI'] = binary.path;
          await git([
            'remote',
            'set-url',
            'origin',
            'https://github.com/sample_apps/other.git',
          ]);
          final changed = await inspect();
          expect(changed['verified'], isFalse);
          expect(changed['ready'], isFalse);
        });
        test(
          'partial stderr stays private during polling and in history',
          () async {
            final job = await call('start', command: 'config validate');
            for (var i = 0; i < 200; i++) {
              final row = await call('poll', id: job['id']);
              expect(jsonEncode(row), isNot(contains('synthetic-fragment')));
              if (row['state'] != 'running') {
                expect(row['code'], 7);
                expect(
                  row['output'].replaceAll('\r', ''),
                  'checking\n[redacted]\n',
                );
                expect(
                  jsonEncode(await call('list')),
                  isNot(contains('synthetic-fragment')),
                );
                return;
              }
              await Future<void>.delayed(const Duration(milliseconds: 25));
            }
            fail('Expected the failing command to finish');
          },
        );
        test(
          'version, output bound, exit codes, receipt and owner isolation',
          () async {
            expect((await call('list'))['readiness']['verified'], isTrue);
            expect((await run('--version'))['cliVersion'], '0.1.0');
            final job = await run('cli info');
            expect(job['output'].replaceAll('\r', ''), 'repo\n[redacted]\n');
            await expectLater(
              call('poll', id: job['id'], asUser: {...actor, 'role': 'viewer'}),
              throwsA(isA<Denied>()),
            );
            final other = await app.access.login(user);
            final second = await app.access.current(other.token, null);
            await expectLater(
              call('poll', id: job['id'], asUser: second),
              throwsA(isA<Denied>()),
            );
            final catalog = await call('list');
            expect(catalog['observed'], contains('cli info'));
            expect(
              catalog['receipts'].first.keys,
              unorderedEquals(['project', 'id', 'state', 'code', 'at']),
            );
            expect((await run('config validate'))['code'], 7);
            final large = await run('--help');
            expect(large['truncated'], isTrue);
            expect(large['output'].length, 32768);
            env['FACTORY_CLI_SHA256'] = '0' * 64;
            expect((await call('list'))['observed'], isEmpty);
            await expectLater(run('info'), throwsA(isA<Denied>()));
          },
        );
        test(
          'mutual exclusion, cancellation, revocation and receipt drain',
          () async {
            final job = await call('start', command: 'assets list');
            await expectLater(run('info'), throwsA(isA<Denied>()));
            await call('cancel', id: job['id']);
            expect((await wait(job['id']))['state'], 'cancelled');
            await call('start', command: 'assets check');
            await app.db.customStatement('DELETE FROM sessions');
            await expectLater(call('list'), throwsA(isA<Denied>()));
            await terminal.close();
            expect(
              await app.db.rows(
                "SELECT id FROM audit WHERE action='cli.finish' AND target LIKE '%/cancelled/%'",
              ),
              hasLength(2),
            );
          },
        );
        test(
          'session expiry cancels the job and drains its receipt before reuse',
          () async {
            final job = await call('start', command: 'assets check');
            final second = await app.access.login(user);
            final next = await app.access.current(second.token, null);
            await app.db.customStatement(
              'UPDATE sessions SET expires=0 WHERE id=?',
              [actor['sid']],
            );
            await expectLater(call('list'), throwsA(isA<Denied>()));
            expect((await call('list', asUser: next))['jobs'], isEmpty);
            expect(
              await app.db.rows(
                "SELECT id FROM audit WHERE action='cli.finish' AND target LIKE ?",
                ['$key/${job['id']}/cancelled/%'],
              ),
              hasLength(1),
            );
            actor = next;
            expect((await run('info'))['state'], 'passed');
          },
        );

        test(
          'closing the terminal drains completion receipts exactly once',
          () async {
            final pending = _PendingReceipt();
            final job = await app.db.runWithInterceptor(
              () => call('start', command: 'config validate'),
              interceptor: pending,
            );
            final target = '$key/${job['id']}/failed/7';
            var closed = false;
            late Future<void> closing;
            try {
              expect(
                await pending.arrived.future.timeout(
                  const Duration(seconds: 10),
                ),
                target,
              );
              closing = terminal.close().then((_) {
                closed = true;
              });
              // Let the serial queue consume close while the write is blocked.
              await Future<void>.delayed(Duration.zero);
              expect(closed, isFalse);
            } finally {
              pending.release.complete();
            }
            await closing.timeout(const Duration(seconds: 5));
            expect(closed, isTrue);
            await terminal.close();
            expect(
              await app.db.rows(
                "SELECT id FROM audit WHERE action='cli.finish' AND target=?",
                [target],
              ),
              hasLength(1),
            );
            await expectLater(call('list'), throwsA(isA<Denied>()));
          },
        );

        test(
          'notes feature adds a reviewed contract and two implementations',
          () async {
            const command = 'cli generate feature notes_contract';
            expect(
              (await call('list'))['commands'],
              contains('$command --dry-run'),
            );
            final dry = await run('$command --dry-run');
            expect(dry['state'], 'passed');
            expect(dry['output'], contains('class JsonNotes'));
            expect(dry['confirm'], isFalse);
            final preview = await run(command);
            expect(preview['confirm'], isTrue, reason: preview.toString());
            expect(preview['output'], contains('class FakeNotes'));
            expect(
              preview['output'],
              contains('test/notes_contract/source_test.dart'),
            );
            expect(Directory('${root.path}/lib').existsSync(), isFalse);
            expect(Directory('${root.path}/test').existsSync(), isFalse);
            expect(
              (await call('confirm', id: preview['id']))['state'],
              'applied',
            );
            final config = File('../../.dart_tool/package_config.json')
                .absolute;
            final result = await Process.run(Platform.resolvedExecutable, [
              '--packages=${config.path}',
              'test/notes_contract/source_test.dart',
            ], workingDirectory: root.path);
            expect(
              result.exitCode,
              0,
              reason: '${result.stdout}${result.stderr}',
            );
            expect(result.stdout, contains('All tests passed'));
            File('${root.path}/lib/example.dart').deleteSync();
            final conflict = await run(command);
            expect(conflict['state'], 'failed');
            expect(conflict['confirm'], isFalse);
          },
        );
        test(
          'apply once after explicit approval, refusing overwrite or secrets',
          () async {
            final target = File('${root.path}/lib/example.dart');
            for (final name in ['hidden', 'invalid']) {
              final job = await run('generate model $name');
              expect(job['state'], 'failed');
              expect(job['output'], isNot(contains('password=test')));
            }
            final preview = await run('generate model user_profile');
            expect(preview['confirm'], isTrue, reason: preview.toString());
            expect(target.existsSync(), isFalse);
            final done = await call('confirm', id: preview['id']);
            expect(done['state'], 'applied');
            expect(target.readAsStringSync(), 'class Example {}\n');
            await expectLater(
              call('confirm', id: preview['id']),
              throwsA(isA<Denied>()),
            );
            expect(
              (await run('generate model user_profile'))['state'],
              'failed',
            );
          },
        );
        test(
          'configuration and origin drift invalidate outstanding previews',
          () async {
            final preview = await run('generate model user_profile');
            File('${root.path}/pubspec.lock').writeAsStringSync('changed');
            await expectLater(
              call('confirm', id: preview['id']),
              throwsA(isA<Denied>()),
            );
            expect(Directory('${root.path}/lib').existsSync(), isFalse);
            await git([
              'remote',
              'set-url',
              'origin',
              'https://github.com/sample_apps/other.git',
            ]);
            await expectLater(run('info'), throwsA(isA<Denied>()));
          },
        );
      });
    });
  });
}
