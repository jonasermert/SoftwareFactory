import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory temp, app;
  late File output;
  final commands = <List<String>>[];
  Future<String> pass(Directory copy, List<String> args) async {
    commands.add(args);
    expect(copy.path, isNot(app.path));
    expect(
      File(p.join(copy.path, 'pubspec.yaml')).readAsStringSync(),
      'name: app',
    );
    expect(Directory(p.join(copy.path, 'build')).existsSync(), isFalse);
    File(p.join(copy.path, 'generated')).createSync();
    return '{"frameworkVersion":"3.41.0","dartSdkVersion":"3.11.0"}';
  }

  setUp(() {
    temp = Directory(
      Directory.systemTemp.createTempSync('host-').resolveSymbolicLinksSync(),
    );
    addTearDown(() => temp.deleteSync(recursive: true));
    app = Directory(p.join(temp.path, 'app'))..createSync();
    File(p.join(app.path, 'pubspec.yaml')).writeAsStringSync('name: app');
    output = File(p.join(temp.path, 'a.json'));
    commands.clear();
  });

  test(
    'offline Flutter worker resolves a real package only in its isolated copy',
    () async {
      File(p.join(app.path, 'pubspec.yaml')).writeAsStringSync('''
name: app
environment:
  sdk: ^3.10.0
dependencies:
  flutter: {sdk: flutter}
dev_dependencies:
  flutter_test: {sdk: flutter}
''');
      final fixture = File(p.join(app.path, 'test', 'offline_test.dart'));
      fixture.createSync(recursive: true);
      fixture.writeAsStringSync("""
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('offline dependency resolution wrote the package configuration', () {
    final config = File('.dart_tool/package_config.json');
    final json = jsonDecode(config.readAsStringSync());
    final names = (json['packages'] as List).map((row) => row['name']);
    expect(names, containsAll(['app', 'flutter', 'flutter_test']));
  });
}
""");
      final result = await checkFlutterHost('local', [app], output: output);
      final row = result['packages']['app'];
      expect(row['passed'], isTrue, reason: jsonEncode(row));
      expect(row['steps']['dependencies']['status'], 'passed');
      expect(result, containsPair('release', null));
      expect(Directory(p.join(app.path, '.dart_tool')).existsSync(), isFalse);
      expect(File(p.join(app.path, 'pubspec.lock')).existsSync(), isFalse);
    },
    skip: Platform.environment['FACTORY_PUB_FIXTURE'] != '1',
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test('isolated offline stages match the baseline, ignore build and preserve inputs', () async {
    final before = await checkFlutterHost(
      'a',
      [app],
      invoke: pass,
      output: output,
    );
    expect(jsonDecode(output.readAsStringSync()), before);
    expect(commands, [
      ['--version', '--machine'],
      ['pub', 'get', '--offline'],
      ['analyze', '--no-pub'],
      ['test', '--no-pub'],
    ]);
    expect(File(p.join(app.path, 'generated')).existsSync(), isFalse);
    File(p.join(app.path, 'build', 'ignored')).createSync(recursive: true);
    final after = await checkFlutterHost(
      'b',
      [app],
      invoke: pass,
      baseline: output,
      offline: false,
    );
    expect(commands[5], ['pub', 'get']);
    expect(after['comparison']['app']['state'], 'comparable');
    expect(after['comparison']['app']['deltaMs'].length, 4);
    expect(after['release'], isNull);
    expect(
      () => compareFlutterHosts(before, {...after, 'host': 'A'}),
      throwsA(isA<Denied>()),
    );
    await expectLater(
      checkFlutterHost('c', [app], invoke: pass, output: output),
      throwsA(isA<Denied>()),
    );
    expect(jsonDecode(output.readAsStringSync()), before);
  });
  test(
    'source, SDK and package set must match before comparing durations',
    () async {
      final before = await checkFlutterHost('a', [app], invoke: pass);
      final next = await checkFlutterHost('b', [app], invoke: pass);
      next['packages']['app']['sdk'][0] = 'other';
      expect(compareFlutterHosts(before, next)['app'], {
        'state': 'different-inputs',
      });
      File(p.join(app.path, 'entrée.dart')).createSync();
      final changed = await checkFlutterHost('c', [app], invoke: pass);
      expect(compareFlutterHosts(before, changed)['app'], {
        'state': 'different-inputs',
      });
      changed['packages'].clear();
      expect(compareFlutterHosts(before, changed)['app'], {
        'state': 'incomplete',
      });
    },
  );
  test(
    'failed, missing, malformed and timed out steps stop only that package',
    () async {
      final before = await checkFlutterHost('a', [app], invoke: pass);
      for (final (status, failure) in [
        ('failed', const ProcessException('flutter', [])),
        ('timeout', TimeoutException('deadline')),
        ('unavailable', const FileSystemException()),
        ('unavailable', null),
      ]) {
        final record = await checkFlutterHost(
          'b',
          [app],
          invoke: (copy, args) async {
            if (failure == null) return '{}';
            if (args.first == 'pub') throw failure;
            return pass(copy, args);
          },
        );
        final row = record['packages']['app'];
        expect(row['passed'], false);
        expect(row['steps'].values.last['status'], status);
        expect(row['steps']['analysis'], isNull);
        expect(compareFlutterHosts(before, record)['app'], {
          'state': 'incomplete',
        });
      }
    },
  );
  test('reject duplicate names, absent manifests, empty lists and invalid labels before running', () async {
    for (final list in [
      [app, app],
      [temp],
      <Directory>[],
    ]) {
      await expectLater(
        checkFlutterHost('a', list, invoke: pass),
        throwsA(isA<Denied>()),
      );
    }
    await expectLater(
      checkFlutterHost('a/b', [app], invoke: pass),
      throwsA(isA<Denied>()),
    );
    expect(commands, isEmpty);
  });
  test('links outside generated directories are refused', () async {
    Link(p.join(app.path, 'linked')).createSync(temp.path);
    await expectLater(
      checkFlutterHost('a', [app], invoke: pass),
      throwsA(isA<Denied>()),
    );
    expect(commands, isEmpty);
  }, skip: Platform.isWindows);
}
