import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

import '../../bin/factory_server.dart' show serveOptions;

void main() {
  test('only standalone serve accepts the ephemeral flag', () {
    expect(serveOptions([]), (port: 8765, container: false));
    expect(serveOptions(['--ephemeral']), (port: 0, container: false));
    expect(serveOptions(['--port', '4012', '--container']), (
      port: 4012,
      container: true,
    ));
    for (final args in [
      ['--port', '0'],
      ['--ephemeral', '--container'],
      ['--ephemeral', '--port', '8765'],
    ]) {
      expect(() => serveOptions(args), throwsFormatException);
    }
  });
  final binary = Platform.environment['FACTORY_DART_BINARY'];
  test(
    'ephemeral loopback listeners use distinct ports and profiles',
    () async {
      final temp = await Directory.systemTemp.createTemp('loopback-serve-');
      addTearDown(() => temp.delete(recursive: true));
      final ready = await Directory('${temp.path}/ready').create();
      final empty = await Directory('${temp.path}/empty').create();
      final db = await BoardStore.open(ready);
      try {
        await Access(db, {}).bootstrap('admin', 'disposable profile test');
      } finally {
        await db.close();
      }

      final root = Directory('../..').absolute.path;
      Future<Process> launch(Directory profile, List<String> options) =>
          Process.start(
            File(binary!).absolute.path,
            ['serve', ...options],
            includeParentEnvironment: false,
            environment: {
              ...checkoutEnvironment(Platform.environment),
              'FACTORY_ROOT': root,
              'FACTORY_LOCAL_SIGN_IN': '1',
              'FACTORY_STATE': profile.path,
            },
          );

      Future<int> start(Directory profile) async {
        final child = await launch(profile, ['--ephemeral']);
        final listening = Completer<int?>();
        final stdout = child.stdout.drain<void>();
        final stderr = child.stderr
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              (line) {
                final match = RegExp(r'^Dashboard http://127\.0\.0\.1:(\d+)$')
                    .firstMatch(line);
                if (match != null && !listening.isCompleted) {
                  listening.complete(int.parse(match[1]!));
                }
              },
              onDone: () {
                if (!listening.isCompleted) listening.complete(null);
              },
            );
        addTearDown(() async {
          child.kill();
          await child.exitCode.timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              child.kill(ProcessSignal.sigkill);
              return child.exitCode;
            },
          );
          await stderr.cancel();
          await stdout;
        });
        return (await listening.future.timeout(const Duration(seconds: 45)))!;
      }

      final first = await start(ready);
      final second = await start(empty);
      expect(first, greaterThan(0));
      expect(second, greaterThan(0));
      expect(second, isNot(first));

      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => client.close(force: true));
      for (final (port, expected) in [(first, 'login'), (second, 'setup')]) {
        final uri = Uri.http('127.0.0.1:$port', '/api/snapshot');
        final request = await client.getUrl(uri);
        request.headers.set('Origin', uri.origin);
        final reply = await request.close();
        final body = jsonDecode(await reply.transform(utf8.decoder).join());
        expect(reply.statusCode, 401);
        expect(body['error'], expected);
        expect(body.containsKey('tasks'), isFalse);
      }
    },
    skip: binary == null ? 'Requires FACTORY_DART_BINARY' : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
