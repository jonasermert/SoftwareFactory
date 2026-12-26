import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const key = 'softwarefactory';
  const user = <String, dynamic>{
    'name': 'writer',
    'sid': 1,
    'role': 'admin',
    'projects': [],
  };
  const item = <String, dynamic>{
    'name': 'Notes',
    'version': '1.0.0',
    'source': 'Local',
    'license': 'MIT',
    'platforms': ['web'],
    'features': ['routing', 'offline', 'tests'],
    'files': {
      'lib/main.dart': 'void main(){}',
      'feature.txt': '{{package}} [{{features}}]',
    },
  };
  const options = <String, dynamic>{
    'Package': 'starter_notes',
    'Organization': 'org.example',
    'Platforms': 'web',
    'Features': 'offline, tests',
  };
  final denied = throwsA(isA<Denied>());
  late Directory state, target;
  late Dashboard app;
  late Map<String, String> env;
  late bool slow;
  late Completer<void> creating;
  late RowData design;
  Future<List<RowData>> visit([
    RowData? button,
    RowData values = const {},
    RowData who = user,
  ]) async {
    final result = await app.operations.handle({
      'project': key,
      'page': 'starters',
      'op': button?['op'] ?? '',
      'ref': button?['ref'] ?? '',
      'fields': <String, dynamic>{...?button?['fixed'], ...values},
    }, () async => who);
    return (result['cards'] as List).cast<RowData>();
  }

  RowData action(List<RowData> rows, String op) => rows
      .expand((row) => (row['actions'] as List).cast<RowData>())
      .singleWhere((r) => r['op'] == op);
  String status(List<RowData> rows) => rows
      .singleWhere((r) => r['title'].startsWith('Flutter project · '))['lines']
      .first;
  Future<List<RowData>> settled() async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < const Duration(minutes: 3)) {
      final result = await visit();
      if (status(result) != 'running') return result;
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    throw StateError('timeout');
  }

  Future<void> start({
    bool real = false,
    Duration lifetime = const Duration(minutes: 30),
  }) async {
    final temp = Directory.systemTemp.createTempSync('starter ');
    state = Directory(temp.resolveSymbolicLinksSync());
    addTearDown(() => state.deleteSync(recursive: true));
    target = Directory('${state.path}/out')..createSync();
    File('${state.path}/templates/$key/v1/template.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(item));
    final sdk = Directory('${state.path}/sdk')..createSync();
    final binary = File(
      "${sdk.path}/bin/${Platform.isWindows ? 'flutter.bat' : 'flutter'}",
    )..createSync(recursive: true);
    if (!Platform.isWindows)
      expect((await Process.run('chmod', ['700', binary.path])).exitCode, 0);
    File('${sdk.path}/packages/flutter/pubspec.yaml')
        .createSync(recursive: true);
    slow = false;
    creating = Completer<void>();
    env = {
      ...Platform.environment,
      'FACTORY_STARTER_ROOT': target.path,
      'FACTORY_FLUTTER_SDK': real
          ? Platform.environment['FACTORY_FLUTTER_SDK']!
          : sdk.path,
      if (!real) 'FACTORY_FLUTTER_REVISION': 'a' * 40,
    };
    final host = StarterHost(
      environment: env,
      lifetime: lifetime,
      executor: real
          ? null
          : (command, cwd, stop) async {
              if (command.argv.contains('--machine'))
                return jsonEncode({
                  'frameworkRevision': 'a' * 40,
                  'frameworkVersion': '3.x',
                });
              expect(command.argv.skip(1), [
                'create',
                '--no-pub',
                '--empty',
                '--org',
                'org.example',
                '--project-name',
                'starter_notes',
                '--platforms',
                'web',
                'starter_notes',
              ]);
              if (slow) {
                Directory('${cwd.path}/starter_notes').createSync();
                creating.complete();
                await stop.whenCancelled;
              }
              if (stop.cancelled) throw StateError('cancelled');
              File('${cwd.path}/starter_notes/pubspec.yaml')
                ..createSync(recursive: true)
                ..writeAsStringSync(
                  'name: starter_notes\nenvironment: {sdk: ^3.13.0}\ndependencies: {flutter: {sdk: flutter}}\n',
                );
              return '';
            },
    );
    app = await Dashboard.open(Directory('../..'), state, starterHost: host);
    addTearDown(app.close);
    design = action(await visit(), 'options');
    await visit(design, options);
  }

  Future<List<RowData>> generate() async {
    await visit(action(await visit(), 'generate'));
    final rows = await settled();
    expect(status(rows), 'ready', reason: jsonEncode(rows));
    return rows;
  }

  Directory staged() =>
      Directory('${target.listSync().single.path}/starter_notes');
  test('pinned generation, evidence, session binding, no overwrite and changed file rejection', () async {
    await start();
    final rows = await generate();
    final install = action(rows, 'install'), save = action(rows, 'recordBuild');
    await visit(save);
    await visit(save);
    expect(
      (await app.db.rows(
        "SELECT body FROM operations WHERE kind='starterEvidence'",
      )).single['body'],
      contains('factory.flutter.starter.v1'),
    );
    final project = staged();
    expect(
      File('${project.path}/feature.txt').readAsStringSync(),
      'starter_notes [offline, tests]',
    );
    for (final path in [
      'test/storage_test.dart',
      'test/navigation_test.dart',
      'test/repository_test.dart',
      'lib/notes/preferences.dart',
      'integration_test/start_test.dart',
    ]) {
      expect(File('${project.path}/$path').existsSync(), true);
    }
    const confirmation = {'Package': 'starter_notes'};
    await expectLater(
      visit(install, confirmation, {...user, 'sid': 4}),
      denied,
    );
    await expectLater(
      visit(install, confirmation, {
        ...user,
        'role': 'operator',
        'projects': [key],
      }),
      denied,
    );
    await expectLater(visit(install, {'Package': 'wrong'}), denied);
    final occupied = Directory('${target.path}/starter_notes')..createSync();
    await expectLater(visit(install, confirmation), denied);
    expect(occupied.listSync(), isEmpty);
    occupied.deleteSync();
    File('${project.path}/feature.txt').writeAsStringSync('modified');
    await expectLater(visit(install, confirmation), denied);
    await expectLater(visit(save), denied);
    await visit(action(rows, 'discard'));
    expect(target.listSync(), isEmpty);
    final next = await generate();
    expect(jsonEncode(next), contains('Stable files reproduced'));
    await expectLater(visit(install, confirmation), denied);
    final published = await visit(action(next, 'install'), confirmation);
    expect(jsonEncode(published), contains('Project taken over'));
    expect(occupied.existsSync(), true);
    expect(File('${occupied.path}/lib/main.dart').existsSync(), true);
    await visit(action(published, 'recordBuild'));
    await expectLater(visit(action(next, 'install'), confirmation), denied);
    expect(target.listSync(), hasLength(1));
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('invalid revision, cancellation and expiry discard stages', () async {
    await start(lifetime: const Duration(seconds: 1));
    env['FACTORY_FLUTTER_REVISION'] = 'b' * 40;
    await visit(action(await visit(), 'generate'));
    expect(status(await settled()), 'failed');
    expect(target.listSync(), isEmpty);
    env['FACTORY_FLUTTER_REVISION'] = 'a' * 40;
    slow = true;
    final running = await visit(action(await visit(), 'generate'));
    await creating.future.timeout(const Duration(seconds: 10));
    await visit(action(running, 'discard'));
    expect(status(await settled()), 'cancelled');
    expect(target.listSync(), isEmpty);
    slow = false;
    await generate();
    await Future<void>.delayed(const Duration(milliseconds: 1150));
    expect(status(await visit()), 'expired');
    expect(target.listSync(), isEmpty);
  });
  for (final features in ['routing', 'routing,offline,tests']) {
    test('generated ${features} dependencies and regression imports', () async {
      await start();
      await visit(design, {...options, 'Features': features});
      final rows = await generate();
      final project = staged();
      final offline = features.contains('offline');
      String read(String relative) {
        final source = File('${project.path}/$relative').readAsStringSync();
        expect(source, isNot(contains('APP_PACKAGE')), reason: relative);
        return source;
      }

      final spec = jsonDecode(read('pubspec.yaml'));
      expect(
        (spec['dependencies'] as Map).keys,
        unorderedEquals([
          'flutter',
          'material_ui',
          'flutter_riverpod',
          'go_router',
          if (offline) 'shared_preferences',
        ]),
      );
      for (final name in [
        'lib/app.dart',
        'lib/main.dart',
        'lib/notes/page.dart',
        'test/navigation_test.dart',
      ]) {
        expect(read(name), contains('package:material_ui/material_ui.dart'));
      }
      expect(read('lib/app.dart'), contains('Destination.note.open'));
      final navigation = read('test/navigation_test.dart');
      expect(navigation, contains('package:starter_notes/app.dart'));
      expect(navigation, contains('overrideWithValue'));
      expect(navigation, contains('MemoryNotes'));
      if (offline) {
        expect(read('lib/notes/provider.dart'), contains('PreferencesNotes()'));
        expect(
          read('test/storage_test.dart'),
          contains('package:starter_notes/notes/preferences.dart'),
        );
        expect(read('test/repository_test.dart'), contains('SIMULATE_LOSS'));
        expect(read('integration_test/start_test.dart'), isNotEmpty);
      }
      await visit(action(rows, 'discard'));
      expect(target.listSync(), isEmpty);
    });
  }
  test('portable evidence compares volatile paths separately', () {
    RowData proof(String value, String local) =>
        starterManifest(item, options, {}, {
          'lib/main.dart': value,
          'android/local.properties': local,
          'build/out': local,
          'windows/flutter/ephemeral/plugin': local,
        });
    final before = proof('a', '1'), after = proof('a', '2');
    expect(before['sha256'], after['sha256']);
    final comparison = compareStarters(before, after);
    expect(comparison['reproduced'], true);
    expect(
      compareStarters(
        before,
        starterManifest(
          item,
          options,
          {'revision': 'b'},
          {'lib/main.dart': 'a'},
        ),
      )['comparable'],
      false,
    );
    expect(comparison['volatile'], hasLength(3));
    expect(compareStarters(before, proof('b', '1'))['changed'], [
      'lib/main.dart',
    ]);
  });
  test(
    'real Flutter starter generation, offline notes and regression suite',
    () async {
      await start(real: true);
      final rows = await generate();
      await visit(action(rows, 'install'), {'Package': 'starter_notes'});
      final generated = '${target.path}/starter_notes';
      final path = '${state.path}/fresh checkout';
      final flutter =
          "${env['FACTORY_FLUTTER_SDK']}/bin/${Platform.isWindows ? 'flutter.bat' : 'flutter'}";
      Future<void> checked(String tool, List<String> args) async {
        final run = await Process.run(tool, args, workingDirectory: generated);
        expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
      }

      await checked(flutter, ['pub', 'get', '--offline']);
      await checked('git', ['init', '-b', 'main']);
      await checked('git', ['add', '.']);
      await checked('git', [
        '-c',
        'user.name=Fixture',
        '-c',
        'user.email=test@example.invalid',
        'commit',
        '-m',
        'Generated Flutter starter',
      ]);
      await checked('git', ['clone', '--no-hardlinks', '.', path]);
      expect(File('$path/pubspec.lock').existsSync(), isTrue);
      expect(Directory('$path/.dart_tool').existsSync(), isFalse);
      for (final args in [
        ['pub', 'get', '--offline', '--enforce-lockfile'],
        [
          'test',
          '--no-pub',
          '--dart-define=SIMULATE_LOSS=true',
          'test/repository_test.dart',
        ],
        ['test', '--no-pub'],
        ['build', 'web', '--release', '--no-pub', '--no-web-resources-cdn'],
      ]) {
        final result = await Process.run(flutter, args, workingDirectory: path);
        if (args.contains('--dart-define=SIMULATE_LOSS=true')) {
          expect(result.exitCode, isNot(0));
          expect(result.stdout, contains('Expected:'));
        } else {
          expect(
            result.exitCode,
            0,
            reason: '${result.stdout}\n${result.stderr}',
          );
        }
      }
      expect(File('$path/build/web/main.dart.js').lengthSync(), greaterThan(0));
      final diff = await Process.run('git', [
        'status',
        '--porcelain',
      ], workingDirectory: path);
      expect(diff.exitCode, 0);
      expect(diff.stdout, isEmpty);
    },
    skip: Platform.environment['FACTORY_STARTER_TEST'] != '1',
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
