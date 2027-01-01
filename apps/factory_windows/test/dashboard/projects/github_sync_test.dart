import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/projects/github_sync.dart';
import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/platform/desktop_engine.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/preview_test.dart' show fixture;

void main() {
  final calls = <String>[];
  setUp(() => calls.clear());
  final status = {
    'mode': 'cli',
    'auto': true,
    'running': false,
    'history': [
      {
        'time': '2026-12-18T14:10:00+00:00',
        'status': 'ok',
        'active': 67,
        'scanned': 214,
        'added': 1,
        'missing': 0,
        'renamed': 1,
        'skipped': 0,
        'changes': ['+ sample_apps/Demo', 'sample_apps/Alt → sample_apps/Neu'],
      },
      {
        'time': '2026-12-17T10:15:00+00:00',
        'status': 'ok',
        'active': 66,
        'scanned': 213,
        'added': 0,
        'missing': 0,
        'renamed': 0,
        'skipped': 0,
        'changes': [],
      },
    ],
  };
  testWidgets(
    'browser sign-in displays only user code and opens the fixed GitHub URL',
    (t) async {
      String? url;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GithubSync(
                open: (value) => url = value,
                onUpdated: () async {},
                request: (path, body) async {
                  final action = jsonDecode(body)['action'];
                  calls.add(action);
                  return action == 'begin'
                      ? '{"code":"ABCD-EFGH","interval":5}'
                      : '{"mode":"off"}';
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(
        find.textContaining('Sign in through the browser with your GitHub app'),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Iv1.demoapp');
      await t.tap(find.text('Start device sign-in'));
      await t.pumpAndSettle();
      expect(url, 'https://github.com/login/device');
      expect(allowedGithubLink(url!), isTrue);
      expect(allowedGithubLink('$url?redirect=example.org'), isFalse);
      expect(find.text('ABCD-EFGH'), findsOneWidget);
      await t.tap(find.text('Cancel sign-in'));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 7));
      expect(calls, ['status', 'begin', 'cancel']);
    },
  );
  testWidgets(
    'manual sync updates dashboard once after background completion',
    (t) async {
      var updated = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GithubSync(
                onUpdated: () async {
                  updated++;
                },
                request: (path, body) async {
                  final action = jsonDecode(body)['action'];
                  calls.add(action);
                  if (action == 'sync')
                    return jsonEncode({
                      ...status,
                      'running': true,
                      'current': 8,
                      'total': 10,
                    });
                  return jsonEncode(status);
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Now synchronize'));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('8 of 10'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(updated, 1);
      expect(calls, ['status', 'sync', 'status']);
    },
  );
  for (final role in ['admin', 'viewer']) {
    testWidgets('catalog tab for $role', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1360, 860);
      addTearDown(t.view.reset);
      final out = Platform.environment['FACTORY_PREVIEWS'];
      if (out != null)
        await t.runAsync(() async {
          for (final name in ['Geist', 'GeistMono', 'MaterialIcons']) {
            final path = name == 'MaterialIcons'
                ? 'fonts/MaterialIcons-Regular.otf'
                : 'assets/fonts/$name.ttf';
            await (FontLoader(name)..addFont(rootBundle.load(path))).load();
          }
        });
      final key = GlobalKey();
      final data = jsonDecode(await fixture('snapshot', ''));
      data['user']['role'] = role;
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FactoryApp(
            desktopSetup: true,
            transport: (path, body) async =>
                jsonEncode(path == 'catalog' ? status : data),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Projects'));
      await t.pumpAndSettle();
      if (role == 'viewer') {
        expect(find.text('GitHub-Sync'), findsNothing);
        return;
      }
      await t.tap(find.text('GitHub-Sync'));
      await t.pumpAndSettle();
      expect(find.textContaining('67 Flutter'), findsOneWidget);
      if (out != null)
        await t.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$out/windows-github-sync.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
    });
  }
}
