import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/platform/updates.dart';
import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/preview_test.dart' show fixture;

import 'package:factory_dashboard/platform/release_links.dart';

void main() {
  test('only canonical Windows releases may launch', () {
    expect(allowedGithubLink(releases), isTrue);
    final url = '$releases/tag/windows-v2.0.0-rc.12';
    expect(allowedGithubLink(url), isTrue);
    for (final value in [
      '$url?token=x',
      '$url/../bad',
      '$url#fragment',
      '$url\n',
      url.replaceFirst('github.com', 'github.com.evil'),
      '$releases/tag/v2.0.0',
    ]) {
      expect(allowedGithubLink(value), isFalse);
    }
  });

  testWidgets('manual check polls and opens only on explicit click', (t) async {
    final opened = <String>[];
    final calls = <String>[];
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(),
        home: Scaffold(
          body: UpdatesDialog(
            open: opened.add,
            request: (path, body) async {
              final payload = jsonDecode(body);
              final action = payload['action'];
              calls.add(action);
              if (action == 'check') expect(payload['previews'], true);
              return jsonEncode({
                'installed': '2.0.0-rc.11',
                'status': switch (action) {
                  'version' => 'idle',
                  'check' => 'checking',
                  _ => 'available',
                },
                if (action == 'status') 'latest': '2.0.0-rc.12',
              });
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(calls, ['version']);
    await t.tap(find.text('Search for updates'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(calls, ['version', 'check', 'status']);
    expect(opened, isEmpty);
    await t.tap(find.text('Opening the release'));
    expect(opened, ['$releases/tag/windows-v2.0.0-rc.12']);
    await t.tap(find.text('Include pre-versions'));
    await t.pumpAndSettle();
    expect(find.text('Opening the release'), findsNothing);
  });

  testWidgets('offline keeps installed version and allows retry', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdatesDialog(
            request: (_, body) async => jsonDecode(body)['action'] == 'version'
                ? '{"installed":"2.0.0","status":"idle"}'
                : '{"status":"network"}',
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Search for updates'));
    await t.pumpAndSettle();
    expect(find.textContaining('You can continue offline.'), findsOneWidget);
    expect(find.textContaining('Installed · 2.0.0'), findsOneWidget);
    expect(find.text('Search for updates'), findsOneWidget);
  });
  for (final role in ['admin', 'viewer']) {
    testWidgets('update dialog for $role', (t) async {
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
            transport: (path, body) async => jsonEncode(
              path == 'updates'
                  ? {
                      'installed': '2.0.0-rc.11',
                      'status': jsonDecode(body)['action'] == 'version'
                          ? 'idle'
                          : 'available',
                      'latest': '2.0.0-rc.12',
                      'checked': '2026-12-18T15:22:00Z',
                    }
                  : data,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      if (role == 'viewer') {
        expect(find.text('Updates'), findsNothing);
        return;
      }
      await t.tap(find.text('Updates'));
      await t.pumpAndSettle();
      await t.tap(find.text('Search for updates'));
      await t.pumpAndSettle();
      expect(find.text('Update Available'), findsOneWidget);
      if (out != null)
        await t.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$out/windows-updates.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
    });
  }
}
