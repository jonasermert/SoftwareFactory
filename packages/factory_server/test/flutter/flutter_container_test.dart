import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:factory_server/src/automation/container_worker.dart' as worker;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory temp, app, work;
  late File script;
  final image = 'local/flutter@sha256:${'a' * 64}';
  final info = <String, dynamic>{
    'OSType': 'linux',
    'MemoryLimit': true,
    'SwapLimit': true,
    'CpuCfsPeriod': true,
    'CpuCfsQuota': true,
    'PidsLimit': true,
  };
  setUp(() {
    temp = Directory(
      Directory.systemTemp
          .createTempSync('container-')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => temp.deleteSync(recursive: true));
    app = Directory(p.join(temp.path, 'app'))..createSync();
    work = Directory(p.join(temp.path, 'work'))..createSync();
    File(p.join(app.path, 'pubspec.yaml')).writeAsStringSync('name: demo');
    script = File('lib/src/automation/container_worker.dart').absolute;
  });
  test('only pinned images, valid budgets and safe mount sources', () {
    final job = flutterContainerPlan(app, image, script);
    final List<String> args = job['argv'];
    String parameter(String name) => args[args.indexOf(name) + 1];
    expect(
      args,
      containsAll([
        '--network=none',
        '--pull=never',
        '--read-only',
        '--security-opt=no-new-privileges',
        '--cap-drop=ALL',
        '--pids-limit=256',
        '--rm',
      ]),
    );
    expect(parameter('--mount'), endsWith('/source,readonly'));
    expect(
      args[args.lastIndexOf('--mount') + 1],
      endsWith('/factory-worker.dart,readonly'),
    );
    expect(parameter('--memory'), '2048m');
    expect(parameter('--memory-swap'), '2048m');
    expect(parameter('--cpus'), '2');
    expect(parameter('--user'), '1000:1000');
    expect(args.sublist(args.length - 4), [
      '--entrypoint',
      'dart',
      image,
      '/factory-worker.dart',
    ]);
    for (final bad in [
      'fixture:latest',
      image.substring(0, image.length - 1),
      '--privileged',
    ]) {
      expect(
        () => flutterContainerPlan(app, bad, script),
        throwsA(isA<Denied>()),
      );
    }
    for (final (cores, mem, seconds) in [
      (0, 512, 1),
      (17, 512, 1),
      (1, 511, 2),
      (1, 32769, 1),
      (1, 1024, 7201),
    ]) {
      expect(
        () => flutterContainerPlan(
          app,
          image,
          script,
          cores: cores,
          memory: mem,
          seconds: seconds,
        ),
        throwsA(isA<Denied>()),
      );
    }
    final bad = Directory(p.join(temp.path, 'app,other'))..createSync();
    File(p.join(bad.path, 'pubspec.yaml')).createSync();
    expect(
      () => flutterContainerPlan(bad, image, script),
      throwsA(isA<Denied>()),
    );
  });
  test(
    'unsupported daemon controls or OS block the run before launch',
    () async {
      for (final key in info.keys) {
        final calls = <String>[];
        await expectLater(
          runFlutterContainer(
            app,
            image,
            script,
            invoke: (args, seconds, token, capture) async {
              calls.add(args[1]);
              capture?.add(utf8.encode(jsonEncode({...info, key: false})));
              return 0;
            },
          ),
          throwsA(isA<Denied>()),
        );
        expect(calls, ['info']);
      }
    },
  );
  for (final failure in [TimeoutException('test'), const Cancelled(), null]) {
    test('only clean up this interrupted job on $failure', () async {
      final calls = <List<String>>[];
      final stop = Cancellation();
      Future<int> invoke(
        List<String> args,
        int seconds,
        Cancellation token,
        BytesBuilder? capture,
      ) async {
        calls.add(args);
        if (capture != null) {
          capture.add(utf8.encode(jsonEncode(info)));
          return 0;
        }
        if (args[1] == 'run') {
          expect(seconds, 1);
          if (failure != null) {
            stop.cancel();
            throw failure;
          }
          return 3;
        }
        expect(seconds, 30);
        expect(token.cancelled, isFalse);
        return 0;
      }

      final pending = runFlutterContainer(
        app,
        image,
        script,
        seconds: 1,
        invoke: invoke,
        stop: stop,
      );
      if (failure == null) {
        expect(await pending, 3);
        expect(calls.length, 2);
      } else {
        await expectLater(pending, throwsA(same(failure)));
        final name = calls[1][calls[1].indexOf('--name') + 1];
        expect(name, isNot(flutterContainerPlan(app, image, script)['name']));
        expect(calls.last, ['docker', 'rm', '--force', name]);
      }
    });
  }
  test(
    'worker copies hidden input and tests offline in the disposable directory',
    () async {
      final commands = <List<String>>[];
      File(p.join(app.path, '.metadata')).writeAsStringSync('source');
      final code = await worker.checkCopy(
        app,
        work,
        invoke: (cwd, args) async {
          expect(cwd.path, work.path);
          final meta = File(p.join(work.path, '.metadata'));
          expect(meta.readAsStringSync(), commands.isEmpty ? 'source' : 'copy');
          meta.writeAsStringSync('copy');
          commands.add(args);
          return args.first == 'test' ? 7 : 0;
        },
      );
      expect(code, 7);
      expect(commands, [
        ['pub', 'get', '--offline'],
        ['test', '--no-pub', '--machine'],
      ]);
      expect(File(p.join(app.path, '.metadata')).readAsStringSync(), 'source');
      await expectLater(worker.checkCopy(app, work), throwsFormatException);
    },
    skip: !Platform.isLinux,
  );
  test('dependency failure stops worker before tests and symlinks are copied as links', () async {
    Link(p.join(app.path, 'loop')).createSync('.');
    expect(
      await worker.checkCopy(
        app,
        work,
        invoke: (cwd, args) async {
          expect(args.first, 'pub');
          expect(Link(p.join(cwd.path, 'loop')).targetSync(), '.');
          return 69;
        },
      ),
      69,
    );
  }, skip: !Platform.isLinux);
}
