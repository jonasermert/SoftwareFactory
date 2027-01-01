import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

class _Session implements EmulatorSession {
  @override
  bool stopped = false;
  int closed = 0;
  @override
  Future<void> close() async {
    closed++;
    stopped = true;
  }
}

void main() {
  late Directory root;
  const sample = 'integration_test/sample_test.dart';
  final calls = <List<String>>[];
  File write(String path, String content) =>
      File(p.joinAll([root.path, ...path.split('/')]))
        ..createSync(recursive: true)
        ..writeAsStringSync(content);
  setUp(() {
    root = Directory(
      Directory.systemTemp.createTempSync('mobile-').resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.deleteSync(recursive: true));
    Directory(p.join(root.path, 'ios', 'Runner.xcworkspace'))
        .createSync(recursive: true);
    write(sample, 'void main(){}');
    calls.clear();
  });
  test('map only failed test cases without labels, preserve nested order', () {
    final result = appleFailures(
      {
        'testNodes': [
          {
            'children': [
              {
                'nodeType': 'Test Case',
                'result': 'Failed',
                'nodeIdentifier': 'a',
                'name': 'private',
              },
              {
                'nodeType': 'Test Case',
                'result': 'Failed',
                'testIdentifier': 'b',
              },
              {
                'nodeType': 'Test Case',
                'result': 'Passed',
                'nodeIdentifier': 'c',
              },
            ],
          },
        ],
      },
      {'a': 'test/a_test.dart'},
    );
    expect(result, [
      {'test': 'a', 'widget': 'test/a_test.dart', 'mapped': true},
      {'test': 'b', 'widget': null, 'mapped': false},
    ]);
    expect(jsonEncode(result), isNot(contains('private')));
  });
  test(
    'CocoaPods and Swift locks come from a detached copy, reject drift',
    () async {
      write(
        'ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved',
        '{}',
      );
      final lock = write('ios/Podfile.lock', 'locked');
      for (final args in [
        ['init', '-q'],
        ['add', '.'],
        [
          '-c',
          'user.name=Test',
          '-c',
          'user.email=test@example.invalid',
          'commit',
          '-qm',
          'fixture',
        ],
      ]) {
        expect(
          Process.runSync('git', args, workingDirectory: root.path).exitCode,
          0,
        );
      }
      late Directory temp;
      Future<String> run(Directory dir, List<String> args) async {
        if (args.first == 'flutter') temp = dir;
        calls.add(args);
        return '';
      }

      final first = await lockedApplePackages(root, 'Runner', run);
      expect(first['locks'].length, 2);
      expect(temp.existsSync(), isFalse);
      expect(calls[0], ['flutter', 'pub', 'get', '--offline']);
      expect(calls[1], ['pod', 'install', '--deployment']);
      expect(
        calls[2],
        containsAll([
          '-onlyUsePackageVersionsFromResolvedFile',
          '-disableAutomaticPackageResolution',
        ]),
      );
      await expectLater(
        lockedApplePackages(root, 'Runner', (cwd, cmd) async {
          if (cmd.first == 'pod')
            File(p.join(cwd.path, 'Podfile.lock')).writeAsStringSync('drift');
          return '';
        }),
        throwsA(isA<Denied>()),
      );
      expect(lock.readAsStringSync(), 'locked');
      await expectLater(
        lockedApplePackages(root, '--bad', run),
        throwsA(isA<Denied>()),
      );
    },
  );
  group('iOS simulator', () {
    const old = '12345678-0000-0000-0000-000000000001';
    const fresh = '12345678-0000-0000-0000-000000000002';
    const runtime = 'example.iOS-18';
    var created = fresh, abort = false;
    setUp(() {
      created = fresh;
      abort = false;
    });
    Future<String> invoke(Directory directory, List<String> args) async {
      calls.add(args);
      expect(directory.path, root.path);
      if (args.first == 'xcode-select')
        return '/Applications/Xcode.app/Contents/Developer';
      if (args.first == 'xcodebuild')
        return jsonEncode({
          'workspace': {
            'schemes': ['Runner', 'Demo'],
          },
        });
      if (args.first == 'flutter' && abort) throw StateError('interrupted');
      if (args[2] == 'list')
        return jsonEncode({
          'runtimes': [
            {'identifier': runtime, 'isAvailable': true},
          ],
          'devicetypes': [
            {'identifier': 'phone'},
          ],
          'devices': {
            'ios': [
              {'udid': old},
            ],
          },
        });
      if (args[2] == 'create') return created;
      return '';
    }

    test(
      'plan only and reject existing or malformed ids without deleting',
      () async {
        expect(
          (await probeApple(root, runtime, 'phone', invoke))['executed'],
          false,
        );
        expect(calls.any((args) => args.contains('create')), false);
        for (final value in [old, 'invalid']) {
          created = value;
          await expectLater(
            probeApple(root, runtime, 'phone', invoke, test: sample),
            throwsA(isA<Denied>()),
          );
        }
        expect(calls.any((args) => args.contains('delete')), false);
      },
    );
    test('abort after boot cleans only the newly created simulator', () async {
      abort = true;
      await expectLater(
        probeApple(root, runtime, 'phone', invoke, test: sample),
        throwsStateError,
      );
      expect(calls.last, ['xcrun', 'simctl', 'delete', fresh]);
      expect(calls.any((args) => args.contains(old)), false);
      expect(calls.any((args) => args.contains('de_DE')), true);
    });
    test(
      'scheme, availability, test path and locale before creation',
      () async {
        for (final attempt in <Future<RowData> Function()>[
          () => probeApple(
            root,
            runtime,
            'phone',
            invoke,
            language: 'EN',
            test: sample,
          ),
          () => probeApple(
            root,
            runtime,
            'phone',
            invoke,
            scheme: 'Other',
            test: sample,
          ),
          () => probeApple(
            root,
            runtime,
            'phone',
            invoke,
            test: 'ios/outside_test.dart',
          ),
          () =>
              probeApple(root, 'example.iOS-10', 'phone', invoke, test: sample),
        ]) {
          await expectLater(attempt(), throwsA(anything));
        }
        expect(calls.any((args) => args.contains('create')), false);
        final result = await probeApple(
          root,
          runtime,
          'phone',
          invoke,
          test: sample,
          scheme: 'Demo',
        );
        expect(result['executed'], true);
        expect(
          calls.singleWhere((args) => args.first == 'flutter').sublist(3),
          ['-d', fresh, '--flavor', 'Demo'],
        );
        expect(calls.where((args) => args.contains('boot')), hasLength(2));
      },
    );
  });
  group('Android emulator', () {
    late _Session proc;
    var occupied = false, abort = false, respond = true;
    String name = 'TestPhone';
    var launches = 0;
    setUp(() {
      proc = _Session();
      occupied = abort = false;
      respond = true;
      name = 'TestPhone';
      launches = 0;
    });
    Future<String> invoke(Directory project, List<String> args) async {
      calls.add(args);
      if (args.first == 'flutter') {
        if (abort) throw StateError('interrupted');
        return '';
      }
      if (args.last == 'devices') return occupied ? 'emulator-5556 device' : '';
      if (args.last == 'sys.boot_completed') return respond ? '1' : '0';
      return '$name\nOK';
    }

    Future<RowData> run({
      int port = 5556,
      String path = sample,
      String snapshot = 'clean',
      Duration timeout = const Duration(seconds: 10),
    }) => exerciseEmulator(
      root,
      'TestPhone',
      snapshot,
      path,
      invoke,
      port: port,
      bootTimeout: timeout,
      start: (args) async {
        expect(
          args,
          containsAll([
            '-read-only',
            '-no-snapshot-save',
            '-no-window',
            '-no-audio',
          ]),
        );
        launches++;
        return proc;
      },
    );
    test(
      'occupied serial, odd port and invalid arguments never launch',
      () async {
        for (final operation in <Future<RowData> Function()>[
          () => run(port: 5555),
          () => run(snapshot: '--write'),
          () => run(path: 'integration_test/../x_test.dart'),
        ]) {
          await expectLater(operation(), throwsA(isA<Denied>()));
        }
        occupied = true;
        await expectLater(run(), throwsA(isA<Denied>()));
        expect(launches, 0);
      },
    );
    test('always terminate owned emulator on abort or test failure', () async {
      abort = true;
      await expectLater(run(), throwsStateError);
      expect(proc.closed, 1);
    });
    test('verify the running AVD before executing the test', () async {
      name = 'foreign';
      await expectLater(run(), throwsA(isA<Denied>()));
      expect(proc.closed, 1);
      expect(calls.any((a) => a.first == 'flutter'), false);
    });
    test('timeout closes the process without touching Flutter', () async {
      respond = false;
      await expectLater(
        run(timeout: Duration.zero),
        throwsA(isA<TimeoutException>()),
      );
      expect(proc.closed, 1);
      expect(calls.any((a) => a.first == 'flutter'), false);
    });
    test(
      'report requested snapshot only and bind the selected serial',
      () async {
        expect(await run(), {
          'test': sample,
          'requestedSnapshot': 'clean',
          'passed': true,
        });
        expect(calls.last, ['flutter', 'test', sample, '-d', 'emulator-5556']);
        expect(proc.closed, 1);
      },
    );
  });
}
