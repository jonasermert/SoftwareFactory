import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_dashboard/desktop_runtime.dart';
import 'package:factory_dashboard/main.dart';
import 'package:factory_dashboard/storage_panel.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'preview_test.dart' show fixture;

void main() {
  final calls = <String>[];
  String? folder;
  final key = GlobalKey();
  setUp(() {
    calls.clear();
    folder = null;
  });
  const created = 'manual-20261225-013000-abcdef12.sqlite3';
  Future<void> start(
    WidgetTester t, {
    String role = 'admin',
    void Function(Map)? backupReply,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1360, 860);
    addTearDown(t.view.reset);
    if (Platform.environment['FACTORY_PREVIEWS'] != null) {
      await t.runAsync(() async {
        for (final name in ['Geist', 'GeistMono', 'MaterialIcons']) {
          final path = name == 'MaterialIcons'
              ? 'fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/$name.ttf';
          await (FontLoader(name)..addFont(rootBundle.load(path))).load();
        }
      });
    }
    final data = jsonDecode(await fixture('snapshot', ''));
    data['user']['role'] = role;
    data['projects'] = [
      ...data['projects'],
      for (var i = 1; i <= 65; i++) {'key': 'demo-$i', 'repository': 'demo/$i'},
    ];
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: FactoryApp(
          desktopSetup: true,
          files: DesktopFiles(
            pickDirectory: () async => 'C:/Projekte/Factory',
            selectDirectory: (value) async {
              folder = value;
            },
            pickDatabase: () async => 'C:/Import/board.sqlite3',
          ),
          transport: (path, body) async {
            if (path != 'storage') return jsonEncode(data);
            final command = jsonDecode(body);
            calls.add(command['action']);
            if (['restore', 'import'].contains(command['action'])) {
              expect(command['confirm'], true);
              return '{"signedOut":true}';
            }
            final reply = <String, dynamic>{
              'folder': r'C:\Users\You\AppData\Local\SoftwareFactory',
              'sqlite': '3.46.1',
              'warning': false,
              'size': 65536,
              'tasks': 6,
              'integrity': true,
              'schema': 1,
              'backups': <Map<String, dynamic>>[
                for (final name in [
                  if (command['action'] == 'backup') created,
                  'manual-20261218-154000-50ede412.sqlite3',
                  'daily-20261218-091500-3c9f0092.sqlite3',
                ])
                  {'file': name, 'size': 65536},
              ],
            };
            if (command['action'] == 'backup') backupReply?.call(reply);
            return jsonEncode(reply);
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    if (role == 'admin') {
      await t.tap(find.text('Data & backups'));
      await t.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester t, String label) async {
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  testWidgets('administrators see database status and can create snapshots', (
    t,
  ) async {
    await start(t);
    expect(find.textContaining('Database checked'), findsOneWidget);
    final out = Platform.environment['FACTORY_PREVIEWS'];
    if (out != null)
      await t.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$out/windows-storage.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    await tap(t, 'Secure now');
    expect(calls, ['status', 'backup']);
    expect(find.text('Backup created · $created'), findsOneWidget);
  });
  for (final failure in [
    'unchanged',
    'empty',
    'wrong kind',
    'ambiguous',
    'different profile',
    'unsafe path',
    'duplicate',
    'malformed size',
    'missing inventory',
  ]) {
    testWidgets('manual backup rejects $failure and refreshes safely', (
      t,
    ) async {
      await start(
        t,
        backupReply: (reply) {
          final rows = reply['backups'] as List;
          final row = rows.first as Map;
          switch (failure) {
            case 'unchanged':
              rows.removeAt(0);
            case 'empty':
              row['size'] = 0;
            case 'wrong kind':
              row['file'] = created.replaceFirst('manual', 'daily');
            case 'ambiguous':
              rows.add(<String, dynamic>{
                ...row.cast<String, dynamic>(),
                'file': created.replaceFirst('abcd', '1234'),
              });
            case 'different profile':
              reply['folder'] = 'C:/other';
            case 'unsafe path':
              row['file'] = '../$created';
            case 'duplicate':
              rows.add(row);
            case 'malformed size':
              row['size'] = '64';
            case 'missing inventory':
              reply.remove('backups');
          }
        },
      );
      await tap(t, 'Secure now');
      expect(find.textContaining('Backup not confirmed.'), findsOneWidget);
      expect(find.textContaining('Backup created'), findsNothing);
      expect(find.byTooltip('Recovery'), findsNothing);
      await tap(t, 'Refresh');
      expect(calls, ['status', 'backup', 'status']);
      expect(find.byTooltip('Recovery'), findsNWidgets(2));
      expect(find.textContaining('Backup not confirmed.'), findsNothing);
    });
  }

  testWidgets('viewers do not see database actions', (t) async {
    await start(t, role: 'viewer');
    expect(find.text('Data & backups'), findsNothing);
    expect(calls, isEmpty);
  });
  testWidgets('restore, import and profile switch require confirmation', (
    t,
  ) async {
    await start(t);
    await t.tap(find.byTooltip('Recovery').first);
    await t.pumpAndSettle();
    expect(
      find.textContaining('clears the queue and run history'),
      findsOneWidget,
    );
    await tap(t, 'Cancel');
    expect(calls, ['status']);
    await tap(t, 'Import SQLite');
    expect(calls, ['status']);
    await tap(t, 'Replacement of data');
    expect(calls, ['status', 'import']);
    await tap(t, 'Change the folder');
    expect(folder, isNull);
    await t.tap(find.widgetWithText(FilledButton, 'Change the folder'));
    await t.pumpAndSettle();
    expect(folder, 'C:/Projekte/Factory');
  });

  final binary = Platform.environment['FACTORY_DART_BINARY'];
  for (final native in [true, false]) {
    if (native && binary == null) continue;
    test(
      '${native ? "Dart" : "Python"} crash restarts only the engine, with a fresh session and no repeated writes',
      () async {
        final temp = await Directory.systemTemp.createTemp();
        final processes = <Process>[];
        final runtime = DesktopRuntime(
          (path) async {
            final p = await Process.start(
              native ? binary! : (Platform.isWindows ? 'python' : 'python3'),
              native ? ['desktop'] : ['-X', 'utf8', '-m', 'scripts.desktop'],
              workingDirectory: '../..',
              environment: {
                'FACTORY_LOCAL_SIGN_IN': '1',
                'FACTORY_STATE': path,
              },
            );
            processes.add(p);
            return p;
          },
          temp.path,
          retryDelay: Duration.zero,
        );
        try {
          await runtime.start();
          final engine = runtime.engine!;
          final credentials = jsonEncode({
            'name': 'admin',
            'password': 'Local test password 4567!',
          });
          await engine.request('setup', credentials);
          await engine.request(
            'tasks',
            jsonEncode({'project': 'demonested', 'title': 'Once'}),
          );
          final ready = Completer<void>();
          runtime.addListener(() {
            if (runtime.engine != null && !ready.isCompleted) ready.complete();
          });
          processes.single.kill();
          await ready.future.timeout(const Duration(seconds: 12));
          expect(runtime.restarts, 1);
          expect(
            jsonDecode(await runtime.engine!.request('snapshot', ''))['error'],
            'login',
          );
          await runtime.engine!.request('login', credentials);
          expect(
            jsonDecode(await runtime.engine!.request('snapshot', ''))['tasks'],
            hasLength(1),
          );
          final pref = File('${temp.path}/preference.txt');
          final profile =
              '${temp.resolveSymbolicLinksSync()}${Platform.pathSeparator}profile';
          await Directory(profile).create();
          await runtime.switchFolder(profile, pref);
          expect(pref.readAsStringSync(), profile);
          expect(
            jsonDecode(await runtime.engine!.request('snapshot', ''))['error'],
            'setup',
          );
          final bad = File('${temp.path}/bad')..writeAsStringSync('invalid');
          await expectLater(
            runtime.switchFolder(bad.path, pref),
            throwsA(anything),
          );
          expect(pref.readAsStringSync(), profile);
          expect(runtime.folder, profile);
        } finally {
          runtime.dispose();
          for (final p in processes) {
            await p.exitCode;
          }
          await temp.delete(recursive: true);
        }
      },
      skip: !native && Platform.environment['FACTORY_ENGINE_TEST'] != '1',
    );
  }
}
