import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

import '../desktop/security_test.dart' show admin, Fixture, code, archive, key, lock;

void main() {
  late Fixture f;
  late PackageManager manager;
  late List<List<String>> commands;
  late RowData request;
  late FlutterExecutor run;
  setUp(() async {
    f = Fixture();
    await f.init();
    request = {
      'action': 'preparePackage',
      'key': key,
      'directory': f.dir.path,
      'offline': true,
      'package': 'demo',
    };
    commands = [];
    run = (dir, args, stop, log) async {
      commands.add(args);
      if (args[1] == 'upgrade') {
        expect(dir.path, isNot(f.dir.path));
        File('${dir.path}/pubspec.lock').writeAsBytesSync(lock('1.2.0'));
      }
      return 0;
    };
    manager = PackageManager(
      f.app,
      execute: (dir, args, stop, log) => run(dir, args, stop, log),
    );
    addTearDown(manager.close);
  });
  Future<RowData> operation(String action, {RowData who = admin}) => manager
      .handle({'action': action, 'id': manager.job['id']}, () async => who);
  Future<RowData> prepare() async {
    final result = await manager.handle(request, () async => admin);
    expect(result['state'], 'copy');
    await manager.running;
    return operation('packageStatus');
  }

  test('catalog, isolated preview, owner, stale lock, sync and duplicate confirmation', () async {
    final item = (await operation('packages'))['projects'].single;
    expect(item['packages'].single['current'], '1.0.0');
    expect(item['packages'].single['constraint'], '^1.0.0');
    final preview = await prepare();
    expect(preview['state'], 'ready');
    expect(preview['changes'], [
      {'name': 'demo', 'before': '1.0.0', 'after': '1.2.0'},
    ]);
    expect(commands, [
      ['pub', 'upgrade', '--no-example', '--offline', 'demo'],
      ['analyze', '--no-pub'],
      ['test', '--no-pub', '--reporter', 'expanded'],
    ]);
    expect(f.lockfile.readAsBytesSync(), lock('1.0.0'));
    await expectLater(
      operation('applyPackage', who: {...admin, 'sid': 6}),
      code('invalid'),
    );
    f.lockfile.writeAsStringSync('# user edit\n', mode: FileMode.append);
    await expectLater(operation('applyPackage'), code('changed'));
    expect(f.lockfile.readAsStringSync(), contains('user edit'));
    await f.git(['restore', 'pubspec.lock']);
    await operation('applyPackage');
    await manager.running;
    expect(manager.job['state'], 'applied');
    expect(commands.last, [
      'pub',
      'get',
      '--offline',
      '--enforce-lockfile',
      '--no-example',
    ]);
    expect(f.lockfile.readAsBytesSync(), lock('1.2.0'));
    await expectLater(operation('applyPackage'), code('invalid'));
  });
  test('failing tests and altered sandbox lock refuse application', () async {
    final original = run;
    var fail = true;
    run = (dir, args, stop, log) async {
      final status = await original(dir, args, stop, log);
      if (args.first == 'test') {
        if (fail) return 2;
        File('${dir.path}/pubspec.lock').writeAsBytesSync(lock('1.3.0'));
      }
      return status;
    };
    expect((await prepare())['state'], 'testFailed');
    await expectLater(operation('applyPackage'), code('invalid'));
    fail = false;
    expect((await prepare())['state'], 'changed');
    expect(f.lockfile.readAsBytesSync(), lock('1.0.0'));
  });
  test(
    'authorization, command validation, override refusal and cancellation',
    () async {
      for (final action in [
        'packages',
        'preparePackage',
        'applyPackage',
        'packageStatus',
        'cancelPackage',
      ]) {
        await expectLater(
          operation(action, who: {...admin, 'role': 'viewer'}),
          throwsA(isA<Denied>()),
        );
      }
      for (final name in ['foo bar', '--major-versions', 'foo&echo']) {
        await expectLater(
          manager.handle({...request, 'package': name}, () async => admin),
          code('invalid'),
        );
      }
      final barrier = Completer<void>();
      run = (dir, args, stop, log) async {
        barrier.complete();
        await stop.whenCancelled;
        return 1;
      };
      await manager.handle(request, () async => admin);
      await barrier.future;
      await expectLater(
        manager.handle(request, () async => admin),
        code('busy'),
      );
      await operation('cancelPackage');
      await manager.running;
      expect(manager.job['state'], 'cancelled');
      await expectLater(operation('applyPackage'), code('invalid'));
      File('${f.dir.path}/pubspec_overrides.yaml')
          .writeAsStringSync('dependency_overrides: {}');
      await f.git(['add', '.']);
      await f.git([
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.com',
        'commit',
        '-m',
        'override',
      ]);
      await expectLater(
        manager.handle(request, () async => admin),
        code('unsupported'),
      );
    },
  );
  test('new advisory data invalidate a ready candidate before write', () async {
    final center = SecurityCenter(f.app, download: () async => archive);
    manager = PackageManager(f.app, execute: run, security: center);
    addTearDown(manager.close);
    request['security'] = true;
    await expectLater(prepare(), code('securityStale'));
    await center.scan();
    expect((await prepare())['state'], 'ready');
    final candidate = manager.job['id'];
    final advisory = center.freshIndex['demo']!.single.$2;
    final original = {...advisory};
    advisory['versions'] = ['1.2.0'];
    await expectLater(operation('applyPackage'), code('securityBlocked'));
    expect(f.lockfile.readAsBytesSync(), lock('1.0.0'));
    expect(manager.job['state'], 'ready');
    expect(center.warnings, isNotEmpty);

    // Reconcile the same reviewed candidate once the feed allows it again.
    advisory
      ..clear()
      ..addAll(original);
    await operation('applyPackage');
    await manager.running;
    await center.running;
    expect(manager.job['id'], candidate);
    expect(manager.job['state'], 'applied');
    expect(f.lockfile.readAsBytesSync(), lock('1.2.0'));
    expect(center.warnings, isEmpty);
    expect(center.result['rows'].single['checked'], 1);
    expect(commands.where((args) => args[1] == 'upgrade'), hasLength(1));
    await expectLater(operation('applyPackage'), code('invalid'));
  });
  test('revocation during apply prevents writes', () async {
    expect((await prepare())['state'], 'ready');
    var count = 0;
    await expectLater(
      manager.handle({
        'action': 'applyPackage',
        'id': manager.job['id'],
      }, () async => ++count == 1 ? admin : {...admin, 'role': 'viewer'}),
      throwsA(isA<Denied>()),
    );
    expect(f.lockfile.readAsBytesSync(), lock('1.0.0'));
  });
  test(
    'offline Flutter upgrade with two cached vm_service releases',
    () async {
      manager = f.app.dependencies;
      await prepareOfflineProject(f);
      request['package'] = 'vm_service';
      final preview = await prepare();
      expect(preview['state'], 'ready', reason: jsonEncode(preview));
      expect(f.lockfile.readAsStringSync(), contains('15.3.0'));
      await operation('applyPackage');
      await manager.running;
      expect(manager.job['state'], 'applied');
      expect(f.lockfile.readAsStringSync(), contains('15.4.0'));
    },
    skip: Platform.environment['FACTORY_PUB_FIXTURE'] != '1',
    timeout: Timeout(Duration(minutes: 4)),
  );
}

Future<void> prepareOfflineProject(Fixture f) async {
  final spec = File('${f.dir.path}/pubspec.yaml');
  spec.writeAsStringSync(
    'name: $key\nenvironment:\n  sdk: ^3.10.0\ndependencies:\n  flutter: {sdk: flutter}\n  vm_service: 15.3.0\n',
  );
  f.lockfile.deleteSync();
  File('${f.dir.path}/.gitignore').writeAsStringSync('.dart_tool/\nbuild/\n');
  final proc = await Process.run('flutter', [
    'pub',
    'get',
    '--offline',
  ], workingDirectory: f.dir.path);
  expect(proc.exitCode, 0, reason: proc.stderr);
  spec.writeAsStringSync(
    spec.readAsStringSync().replaceFirst('15.3.0', '^15.0.0') +
        'dev_dependencies:\n  flutter_test: {sdk: flutter}\n',
  );
  Directory('${f.dir.path}/test').createSync();
  File('${f.dir.path}/test/app_test.dart').writeAsStringSync(
    "import 'package:flutter_test/flutter_test.dart';\nvoid main(){test('sum',()=>expect(1+1,2));}\n",
  );
  await f.git(['add', '.']);
  await f.git([
    '-c',
    'user.name=Test',
    '-c',
    'user.email=test@example.com',
    'commit',
    '-m',
    'fixture',
  ]);
}
