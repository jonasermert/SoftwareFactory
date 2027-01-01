import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_core/desktop_probe.dart';
import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  const admin = {'name': 'private-user', 'role': 'admin', 'sid': 99999};
  late Directory state;
  setUp(() {
    state = Directory.systemTemp.createTempSync('private-setup-');
    addTearDown(() => state.deleteSync(recursive: true));
  });

  Future<Dashboard> server() async {
    final app = await Dashboard.open(
      Directory('../..'),
      state,
      reports: Directory(p.join(state.path, 'runs'))..createSync(),
      gitHubView: GitHubView({}, [], {}),
    );
    addTearDown(app.close);
    return app;
  }

  Map<String, String> states(Map report) {
    final json = jsonEncode(report);
    for (final value in [
      'private-user',
      'secret-value',
      '99999',
      'PermissionError',
      state.path,
    ]) {
      expect(json, isNot(contains(value)));
    }
    final rows = report['checks'] as List;
    expect(
      rows.every(
        (row) => row['next'] is String && (row['next'] as String).isNotEmpty,
      ),
      isTrue,
    );
    return {for (final row in rows) row['id']: row['state']};
  }

  test(
    'minimal setup probes are private and non-admins cannot start a probe',
    () async {
      final app = await server();
      var probes = 0;
      final before = state.listSync().map((entry) => entry.path).toSet();
      await IOOverrides.runZoned(
        () async {
          for (final role in ['viewer', 'operator', 'developer']) {
            await expectLater(
              app.setupCheck({...admin, 'role': role}),
              throwsA(isA<Denied>()),
            );
          }
          expect(probes, 0);
          final report = await app.setupCheck(admin);
          expect(report['host'], 'server');
          final observed = states(report);
          expect(observed, containsPair('profile', 'ok'));
          expect(observed, containsPair('board', 'ok'));
          expect(observed, containsPair('reports', 'ok'));
          expect(probes, 1);
        },
        createFile: (path) {
          if (p.basename(path).startsWith('.factory-probe-')) probes++;
          return Zone.root.run(() => File(path));
        },
      );
      expect(state.listSync().map((entry) => entry.path).toSet(), before);
    },
  );

  test('a failed setup write is isolated and can be retried', () async {
    final app = await server();
    final failed = await IOOverrides.runZoned(
      () => app.setupCheck(admin),
      createFile: (path) {
        if (p.basename(path).startsWith('.factory-probe-')) {
          throw const FileSystemException(
            'PermissionError: private-user/secret-value',
          );
        }
        return Zone.root.run(() => File(path));
      },
    );
    final checks = states(failed);
    expect(checks['profile'], 'blocked');
    expect(checks['board'], 'ok');
    expect(checks['reports'], 'ok');
    expect(states(await app.setupCheck(admin))['profile'], 'ok');
    expect(
      state.listSync().where(
        (entry) => p.basename(entry.path).startsWith('.factory-probe-'),
      ),
      isEmpty,
    );
  });

  test(
    'read-only profile reports a blocked write, then recovers on disk',
    () async {
      if ((await Process.run('id', ['-u'])).stdout.toString().trim() == '0') {
        markTestSkipped('Needs an unprivileged POSIX process');
        return;
      }
      final app = await server();
      Future<void> mode(String bits) async =>
          expect((await Process.run('chmod', [bits, state.path])).exitCode, 0);
      try {
        await mode('500');
        expect(states(await app.setupCheck(admin))['profile'], 'blocked');
      } finally {
        await mode('700');
      }
      expect(states(await app.setupCheck(admin))['profile'], 'ok');
    },
    skip: Platform.isWindows,
  );

  test('GitHub credential preflight checks regular file and size without content access', () {
    final file = File(p.join(state.path, 'secret-value'));
    expect(validGitHubTokenFile(state.statSync()), isFalse);
    expect(validGitHubTokenFile(file.statSync()), isFalse);
    for (final size in [0, 1, 8192, 8193]) {
      file.writeAsBytesSync(List.filled(size, 255));
      expect(validGitHubTokenFile(file.statSync()), size > 0 && size <= 8192);
    }
    file.deleteSync();
    expect(validGitHubTokenFile(file.statSync()), isFalse);
  });

  final binary = Platform.environment['FACTORY_DART_BINARY'];
  test('desktop detects SDK recovery, version drift, changed CLI and cache without disclosing paths', () async {
    final bin = Directory(p.join(state.path, 'tools', 'bin'))
      ..createSync(recursive: true);
    final sdk = Directory(p.join(state.path, 'sdk'))..createSync();
    File tool(String name) {
      final path = File(p.join(bin.path, name))
        ..writeAsStringSync('private-user');
      expect(Process.runSync('chmod', ['700', path.path]).exitCode, 0);
      return path;
    }

    void metadata(Directory root, String version) {
      final file = File(
        p.join(root.path, 'bin', 'cache', 'flutter.version.json'),
      );
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode({'frameworkVersion': version}));
    }

    tool('git');
    final cli = tool('private-cli');
    final pipe = await DesktopProbe.launch(
      [
        '/usr/bin/env',
        'PATH=${bin.path}',
        'PUB_CACHE=${state.path}',
        'FLUTTER_ROOT=${sdk.path}',
        'FACTORY_CLI=${cli.path}',
        'FACTORY_CLI_SHA256=${sha256.convert(cli.readAsBytesSync())}',
        File(binary!).absolute.path,
        'desktop',
      ],
      state,
      root: Directory('../..'),
    );
    addTearDown(pipe.close);
    await pipe.call('setup', {
      'name': 'admin',
      'password': 'only-a-fixture-password',
    });
    Future<Map<String, String>> check() async =>
        states(await pipe.call('overview', {'action': 'setupCheck'}));
    Future<Object?> issue() async => (await pipe.call('checks', {
      'action': 'status',
      'key': 'softwarefactory',
    }))['startIssue'];
    final missing = await check();
    expect(missing['flutter'], 'optional');
    expect(missing['sdkMatch'], 'optional');
    expect(missing['cliBinary'], 'ok');
    expect(missing['pubCache'], 'optional');
    expect(await issue(), 'sdk');
    expect((await pipe.call('snapshot'))['tasks'], isA<List>());
    tool('flutter');
    metadata(bin.parent, '3.44.0');
    metadata(sdk, '3.44.0');
    cli.writeAsStringSync('changed');
    File(p.join(state.path, 'hosted', 'package'))
      ..createSync(recursive: true)
      ..writeAsStringSync('1234');
    final restored = await check();
    expect(restored['flutter'], 'ok');
    expect(restored['sdkMatch'], 'ok');
    expect(restored['cliBinary'], 'optional');
    expect(restored['pubCache'], 'ok');
    expect(await issue(), isNull);
    metadata(sdk, '3.41.0');
    expect((await check())['sdkMatch'], 'optional');
  }, skip: !Platform.isLinux || binary == null);
}
