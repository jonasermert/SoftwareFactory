import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_dashboard/desktop_runtime.dart';
import 'package:factory_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'preview_test.dart' show fixture;

void main() {
  const native = bool.fromEnvironment(
    'FACTORY_DART_ENGINE',
    defaultValue: true,
  );
  for (final role in ['admin', 'viewer']) {
    testWidgets('desktop automation follows the build and role ($role)', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 940);
      addTearDown(t.view.reset);
      final board = jsonDecode(await fixture('snapshot', ''));
      board['user']['role'] = role;
      final calls = <String>[];
      await t.pumpWidget(
        FactoryApp(
          desktopSetup: true,
          transport: (path, body) async {
            if (path == 'automation') {
              calls.add(jsonDecode(body)['action']);
              return '{"desktop":true,"connected":false,"jobs":["agents"],"runs":[]}';
            }
            return jsonEncode(board);
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Projects').first);
      await t.pumpAndSettle();
      final entry = find.widgetWithText(ChoiceChip, 'Automation');
      if (native && role == 'admin') {
        expect(entry, findsOneWidget);
        await t.tap(entry);
        await t.pumpAndSettle();
        expect(calls, ['list']);
      } else {
        expect(entry, findsNothing);
        expect(calls, isEmpty);
      }
    });
  }

  test('profile selection requires a signed-out desktop response', () async {
    final temporary = await Directory.systemTemp.createTemp('profile-probe-');
    final root = Directory(temporary.resolveSymbolicLinksSync());
    addTearDown(() => root.delete(recursive: true));
    final first = await Directory('${root.path}/first').create();
    final candidate = await Directory(
      '${root.path}${Platform.pathSeparator}candidate',
    ).create();
    final preference = File('${root.path}/profile.txt')
      ..writeAsStringSync(first.path);
    final script = File('${root.path}/fixture.dart')
      ..writeAsStringSync(r'''
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  await for (final line in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final request = jsonDecode(line);
    stdout.writeln(request['path'] == 'snapshot'
        ? args.single
        : '{"status":200,"body":{"alive":true}}');
  }
}
''');
    final sdk = Platform.environment['FLUTTER_ROOT'];
    final dart = sdk == null
        ? 'dart'
        : '$sdk/bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}';
    const setup = {
      'status': 401,
      'body': {'error': 'setup', 'localTools': true},
    };
    var reply = setup;
    final children = <Process>[];
    final runtime = DesktopRuntime((folder) async {
      final process = await Process.start(dart, [
        script.path,
        jsonEncode(folder == first.path ? setup : reply),
      ]);
      children.add(process);
      return process;
    }, first.path);
    addTearDown(() async {
      runtime.dispose();
      for (final child in children) {
        await child.exitCode.timeout(const Duration(seconds: 10));
      }
    });

    await runtime.start();
    final engine = runtime.engine!;
    if (!Platform.isWindows) {
      final link = Link('${root.path}/alias')..createSync(first.path);
      await runtime.switchFolder(link.path, preference);
      expect(children, hasLength(1));
      expect(runtime.engine, same(engine));
    }

    final revision = runtime.revision;
    for (final invalid in <Map<String, Object>>[
      {
        'status': 200,
        'body': {'error': 'setup'},
      },
      {
        'status': 409,
        'body': {'error': 'stale'},
      },
      {
        'status': '401',
        'body': {'error': 'login'},
      },
      {
        'status': 401,
        'body': {'error': 'invalid'},
      },
      {
        'status': 401,
        'body': {'error': 'login', 'tasks': []},
      },
    ]) {
      reply = invalid;
      await expectLater(
        runtime.switchFolder(candidate.path, preference),
        throwsA(anything),
      );
      expect(
        await children.last.exitCode.timeout(const Duration(seconds: 5)),
        0,
      );
      expect(runtime.engine, same(engine));
      expect(runtime.revision, revision);
      expect(runtime.folder, first.path);
      expect(preference.readAsStringSync(), first.path);
      expect(jsonDecode(await engine.request('health', '')), {'alive': true});
    }

    reply = {
      'status': 401,
      'body': {'error': 'login'},
    };
    await runtime.switchFolder(candidate.path, preference);
    expect(runtime.engine, isNot(same(engine)));
    expect(runtime.revision, revision + 1);
    expect(runtime.folder, candidate.path);
    expect(preference.readAsStringSync(), candidate.path);
    expect(
      root.listSync().where((entry) => entry.path.endsWith('.tmp')),
      isEmpty,
    );
  });

  final binary = Platform.environment['FACTORY_DART_BINARY'];
  test(
    'delayed engine startup cannot undo a completed profile switch',
    () async {
      final temp = await Directory.systemTemp.createTemp('profile-order-');
      final root = Directory(temp.resolveSymbolicLinksSync());
      final first = await Directory('${root.path}/first').create();
      final pending = await Directory(
        '${root.path}${Platform.pathSeparator}pending',
      ).create();
      final last = await Directory('${root.path}${Platform.pathSeparator}last')
          .create();
      final preference = File('${root.path}/profile.txt');
      final gate = Completer<void>();
      final waiting = Completer<void>();
      final children = <Process>[];
      final runtime = DesktopRuntime((folder) async {
        if (folder == pending.path) {
          waiting.complete();
          await gate.future;
        }
        final process = await Process.start(
          binary!,
          ['desktop'],
          workingDirectory: '../..',
          environment: {'FACTORY_LOCAL_SIGN_IN': '1', 'FACTORY_STATE': folder},
        );
        children.add(process);
        return process;
      }, first.path);
      try {
        await runtime.start();
        expect(runtime.engine, isNotNull);
        final rejected = expectLater(
          runtime.switchFolder(pending.path, preference),
          throwsStateError,
        );
        await waiting.future;
        await runtime.switchFolder(last.path, preference);
        final active = runtime.engine;
        gate.complete();
        await rejected;
        expect(runtime.folder, last.path);
        expect(preference.readAsStringSync(), last.path);
        expect(runtime.engine, same(active));
        expect(
          jsonDecode(await active!.request('snapshot', ''))['error'],
          'setup',
        );
      } finally {
        if (!gate.isCompleted) gate.complete();
        runtime.dispose();
        for (final p in children) {
          await p.exitCode.timeout(const Duration(seconds: 10));
        }
        await root.delete(recursive: true);
      }
    },
    skip: binary == null,
  );
}
