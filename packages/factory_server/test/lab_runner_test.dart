import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory temp, app;
  late String sdk, head;
  Future<String> git(List<String> args) async {
    final r = await Process.run('git', [
      '-c',
      'user.email=test@example.invalid',
      '-c',
      'user.name=fixture',
      '-c',
      'core.autocrlf=false',
      ...args,
    ], workingDirectory: app.path);
    expect(r.exitCode, 0, reason: r.stderr as String);
    return (r.stdout as String).trim();
  }

  Future<String> commit() async {
    await git(['add', '.']);
    await git(['commit', '-qm', 'example']);
    return git(['rev-parse', 'HEAD']);
  }

  File file(String name) => File(p.join(app.path, name));
  Future<Map<String, dynamic>> run(List<String> args, {String? at}) =>
      runFlutterLab([app.path, at ?? head, sdk, ...args, '--trusted']);

  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('lab tool ');
    sdk = p.join(temp.path, Platform.isWindows ? 'mock.exe' : 'mock');
    final source = File(p.join(temp.path, 'sdk.dart'))
      ..writeAsStringSync(r'''
import 'dart:io';
Future<void> main(List<String> args) async {
  if(args.first=='--version'){
    print('{"frameworkVersion":"test","frameworkRevision":"rev","dartSdkVersion":"3"}');
    return;
  }
  if(Platform.environment['CI']!='true')exit(44);
  stdout.add([255, ...'private log'.codeUnits]);
  if(args.first=='analyze'){
    final text=File('pubspec.yaml').readAsStringSync();
    if(text.contains('broken'))exit(7);
    if(text.contains('delay')) await Future.delayed(const Duration(seconds:60));
  }
  if(args.first=='doc'){File('doc.txt').writeAsStringSync('docs');stdout.write('token=hidden');}
  if(args.first=='build'){
    Directory('build/web').createSync(recursive:true);
    for(final n in ['index.html','main.dart.js','flutter_bootstrap.js']){
      File('build/web/$n').writeAsStringSync('web');
    }
  }
}
''');
    final dart = p.join(
      p.dirname(Platform.resolvedExecutable),
      Platform.isWindows ? 'dart.exe' : 'dart',
    );
    final build = await Process.run(dart, [
      'compile',
      'exe',
      source.path,
      '-o',
      sdk,
    ], workingDirectory: temp.path);
    expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
  });
  tearDownAll(() async {
    await temp.delete(recursive: true);
  });
  setUp(() async {
    app = await temp.createTemp('app ');
    await git(['init', '-q']);
    file('pubspec.yaml').writeAsStringSync('name: demo\n');
    head = await commit();
  });

  test('web build executes historical commit, preserves source and hashes raw output', () async {
    file('pubspec.yaml').writeAsStringSync('name: broken\n');
    await commit();
    final data = await run(['--target', 'web']);
    expect(data['passed'], true);
    expect(data['artifacts'], hasLength(3));
    expect(
      data['steps'][1]['logSha256'],
      sha256.convert([255, ...utf8.encode('private log')]).toString(),
    );
    expect(data['steps'][0]['sdk']['frameworkRevision'], 'rev');
    expect(jsonEncode(data), isNot(contains('private log')));
    expect(await git(['status', '--porcelain']), '');
    expect(file('pubspec.yaml').readAsStringSync(), 'name: broken\n');
  });
  test(
    'explicit patch only affects the trial and stops after failed analysis',
    () async {
      final patch = File(p.join(temp.path, 'candidate.patch'))
        ..writeAsStringSync(
          'diff --git a/pubspec.yaml b/pubspec.yaml\n--- a/pubspec.yaml\n+++ b/pubspec.yaml\n@@ -1 +1 @@\n-name: demo\n+name: broken\n',
        );
      final data = await run(['--patch', patch.path]);
      expect(data['passed'], false);
      expect(data['patches'], [
        sha256.convert(patch.readAsBytesSync()).toString(),
      ]);
      expect(data['steps'], hasLength(3));
      expect(data['steps'][2]['exit'], 7);
      expect(file('pubspec.yaml').readAsStringSync(), 'name: demo\n');
      expect(await git(['status', '--porcelain']), '');
    },
  );
  test('timeout is distinct from a nonzero exit', () async {
    file('pubspec.yaml').writeAsStringSync('name: delay\n');
    final data = await run(['--timeout', '2'], at: await commit());
    expect(data['steps'][2], containsPair('timedOut', true));
    expect(data['steps'][2]['exit'], isNull);
    expect(data['passed'], false);
  });
  test(
    'missing trust, unsafe arguments and committed outputs fail closed',
    () async {
      await expectLater(
        runFlutterLab([app.path, head, sdk]),
        throwsA(isA<Denied>()),
      );
      for (final pair in [
        ['--integration', '--help'],
        ['--package', '../'],
        ['--package', r'C:\other'],
        ['--timeout', '3601'],
      ]) {
        await expectLater(run(pair), throwsA(isA<Denied>()));
      }
      expect(
        flutterLabPlan('checks', 'emulator-5554').last.last,
        'emulator-5554',
      );
      expect(
        () => flutterLabPlan(Platform.isWindows ? 'linux' : 'windows'),
        throwsA(isA<Denied>()),
      );
      file('build/old').createSync(recursive: true);
      await expectLater(run([], at: await commit()), throwsA(isA<Denied>()));
    },
  );
  test(
    'platform output contracts reject incomplete and linked results',
    () async {
      for (final pair in {
        'ios': 'build/ios/Runner.app/Info.plist',
        'macos': 'build/macos/Demo.app/Contents/Info.plist',
        'linux': 'build/linux/x64/release/bundle/data/icudtl.dat',
        'windows': 'build/windows/x64/runner/Release/ex.exe',
        'apk': 'build/app/outputs/flutter-apk/app-debug.apk',
        'checks': 'coverage/lcov.info',
      }.entries) {
        file(pair.value).createSync(recursive: true);
        expect(await flutterLabArtifacts(app, pair.key), contains(pair.value));
      }
      file('build/web/index.html').createSync(recursive: true);
      await expectLater(
        flutterLabArtifacts(app, 'wasm'),
        throwsA(isA<Denied>()),
      );
      file('build/web/flutter_bootstrap.js').createSync();
      file('build/web/main.dart.wasm').createSync();
      expect(await flutterLabArtifacts(app, 'wasm'), hasLength(3));
      if (!Platform.isWindows) {
        Link(file('build/web/link').path).createSync(sdk);
        await expectLater(
          flutterLabArtifacts(app, 'wasm'),
          throwsA(isA<Denied>()),
        );
      }
    },
  );
  test(
    'package probe isolates docs and reports changes with masked logs',
    () async {
      file('notes.txt').writeAsStringSync('untracked');
      final report = await packageProbe([app.path, sdk, 'docs', '--trusted']);
      expect(report['changed'], {'doc.txt': 'added'});
      expect(report['logs'][1][0], ['doc']);
      expect(report['logs'][1][2], contains('token=***'));
      expect(await git(['status', '--porcelain']), '?? notes.txt');
      await expectLater(
        packageProbe([app.path, sdk, 'publish', '--trusted']),
        throwsA(isA<Denied>()),
      );
    },
  );
  test(
    'example uses a private override and refuses existing overrides and links',
    () async {
      final path = p.join('example', 'pubspec_overrides.yaml');
      file('example/pubspec.yaml').createSync(recursive: true);
      final args = [app.path, sdk, 'example', '--trusted'];
      expect((await packageProbe(args))['changed'], {path: 'added'});
      expect(file(path).existsSync(), isFalse);
      file(path).writeAsStringSync('kept');
      await expectLater(
        packageProbe(args),
        throwsA(isA<FileSystemException>()),
      );
      expect(file(path).readAsStringSync(), 'kept');
      if (!Platform.isWindows) {
        Link(file('linked').path).createSync(sdk);
        await expectLater(
          packageProbe([app.path, sdk, 'docs', '--trusted']),
          throwsA(isA<Denied>()),
        );
      }
    },
  );
}
