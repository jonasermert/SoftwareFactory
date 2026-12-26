import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory temp, app, logs;
  File log(Map data, String name) => File(p.join(logs.path, data['run'], name));
  setUp(() {
    temp = Directory(
      Directory.systemTemp.createTempSync('limits-').resolveSymbolicLinksSync(),
    );
    addTearDown(() => temp.deleteSync(recursive: true));
    app = Directory(p.join(temp.path, 'app'))..createSync();
    logs = Directory(p.join(temp.path, 'logs'));
    File(p.join(app.path, 'pubspec.yaml')).writeAsStringSync('name: sample');
  });
  test(
    'reject invalid time budgets, partial limits and internal logs',
    () async {
      for (final value in [0, 7201]) {
        await expectLater(
          localFlutterTest(app, logs, seconds: value),
          throwsA(isA<Denied>()),
        );
      }
      for (final (cpu, memory) in [
        (1, null),
        (null, 96),
        (1, 63),
        (0, 128),
        (86401, 96),
        (2, 65537),
      ]) {
        await expectLater(
          localFlutterTest(app, logs, cpuSeconds: cpu, memoryMiB: memory),
          throwsA(isA<Denied>()),
        );
      }
      await expectLater(localFlutterTest(app, app), throwsA(isA<Denied>()));
      if (!Platform.isWindows) {
        Link(logs.path).createSync(app.path);
        await expectLater(
          localFlutterTest(app, Directory(p.join(logs.path, 'bad'))),
          throwsA(isA<Denied>()),
        );
        expect(Directory(p.join(app.path, 'bad')).existsSync(), isFalse);
      }
    },
  );
  group('Linux process groups', () {
    test(
      'a child ignoring termination cannot outlive a passing test',
      () async {
        final result = await localFlutterTest(
          app,
          logs,
          seconds: 20,
          command: [
            Platform.resolvedExecutable,
            File('test/fixtures/session.dart').absolute.path,
          ],
        );
        expect(
          result['status'],
          'passed',
          reason: log(result, 'stderr.log').readAsStringSync(),
        );
        expect(log(result, 'events.jsonl').readAsBytesSync(), [0, 255, 10]);
        expect(log(result, 'stderr.log').readAsStringSync(), 'diagnostic\n');
        expect(
          log(result, 'result.json').parent.statSync().mode & 0x1ff,
          0x1c0,
        );
        expect(File(p.join(app.path, 'started')).existsSync(), isTrue);
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(File(p.join(app.path, 'leaked')).existsSync(), isFalse);
      },
    );
    test('deadline frees file lock and preserves separate results', () async {
      Future<Map> lock(int seconds) => localFlutterTest(
        app,
        logs,
        seconds: 1,
        command: ['flock', '-n', 'lock', 'sleep', '$seconds'],
        cpuSeconds: 1,
        memoryMiB: 96,
      );
      final a = await lock(20);
      expect(a['status'], 'timeout');
      expect(File(p.join(app.path, 'lock')).existsSync(), isTrue);
      expect((await lock(0))['status'], 'passed');
      final b = await localFlutterTest(app, logs, command: ['false']);
      expect(b['exitCode'], 1);
      expect(a['run'], isNot(b['run']));
      expect(jsonDecode(log(a, 'result.json').readAsStringSync()), a);
      expect(jsonDecode(log(b, 'result.json').readAsStringSync()), b);
    });
    test(
      'concurrent process retains its own budget when an allocation fails',
      () async {
        Future<Map> limited(List<String> args) => localFlutterTest(
          app,
          logs,
          command: args,
          cpuSeconds: 1,
          memoryMiB: 96,
          seconds: 8,
        );
        final other = limited(['sleep', '1.4']);
        final failed = await limited([
          'dd',
          'if=/dev/zero',
          'of=/dev/null',
          'bs=192M',
          'count=1',
        ]);
        expect(failed['status'], 'failed');
        expect(log(failed, 'stderr.log').lengthSync(), greaterThan(0));
        expect((await other)['status'], 'passed');
        final limits = await limited([
          'prlimit',
          '--as',
          '--cpu',
          '--noheadings',
          '--output=RESOURCE,SOFT,HARD',
        ]);
        final text = log(limits, 'events.jsonl').readAsStringSync();
        expect(text, contains(RegExp(r'AS\s+100663296\s+100663296')));
        expect(text, contains(RegExp(r'CPU\s+1\s+1')));
      },
    );
    test('a cancelled run cannot write a passing result', () async {
      final token = Cancellation();
      final pending = localFlutterTest(
        app,
        logs,
        stop: token,
        command: ['sleep', '20'],
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      token.cancel();
      final data = await pending;
      expect(data['status'], 'cancelled');
      expect(data['exitCode'], isNull);
      expect(jsonDecode(log(data, 'result.json').readAsStringSync()), data);
    });
  }, skip: !Platform.isLinux);
}
