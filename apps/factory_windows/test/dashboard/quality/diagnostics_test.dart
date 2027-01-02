import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'checks_test.dart' show sample, older, start, folder;

void main() {
  testWidgets('a missing SDK blocks reruns but keeps findings actionable', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var missing = true;
    final calls = <String>[];
    await start(t, (payload) async {
      calls.add(payload['action']);
      return {
        'startIssue': missing ? 'sdk' : null,
        'history': [
          {...sample, 'status': 'failed', 'code': 1},
        ],
        'output': 'Previous failure',
        'diagnosis': {
          'id': sample['id'],
          'findings': [
            {
              'title': 'Selection lost',
              'category': 'Test failure',
              'hint': 'Check the selection',
              'locations': [],
              'target': {
                'file': 'test/meal_plan_test.dart',
                'name': 'Selection lost',
              },
            },
          ],
        },
      };
    });
    final retry = find.widgetWithText(FilledButton, 'Just start this test');
    final task = find.widgetWithText(OutlinedButton, 'Create task');
    expect(t.widget<FilledButton>(retry).onPressed, isNull);
    expect(t.widget<OutlinedButton>(task).onPressed, isNotNull);
    expect(find.text('Previous failure'), findsOneWidget);
    missing = false;
    await t.ensureVisible(find.text('Refresh'));
    await t.tap(find.text('Refresh'));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(retry).onPressed, isNotNull);
    expect(calls, ['status', 'status']);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'diagnosis binds source, board confirmation and retry to the selected run',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1000, 1090);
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
      final calls = <Map>[];
      await start(t, (payload) async {
        calls.add(payload);
        if (payload['action'] == 'source') return {'ok': true};
        if (payload['action'] == 'task') return {'task': 42};
        if (payload['action'] == 'rerun')
          return {
            'history': [sample],
          };
        return {
          'history': [
            {...sample, 'status': 'failed', 'code': 1},
            {...older, 'mode': 'test', 'started': '2026-12-18T12:30:00Z'},
          ],
          'output': '00:02 +8 -1: Weekly plan retains selection after restart [E]\n  Expected: <3>\n    Actual: <2>\n  test/meal_plan_test.dart 42:9    main.<fn>',
          'diagnosis': {
            'id': 'demo',
            'baseline': {...older, 'mode': 'test', 'delta': 1.5},
            'findings': [
              {
                'title': 'Weekly plan retains selection after restart',
                'category': 'Expectations injured',
                'hint': 'Compare Shall and Is. Check the test data first, and then the calculation in the application code.',
                'locations': [
                  {'file': 'test/meal_plan_test.dart', 'line': 42, 'column': 9},
                ],
                'target': {
                  'name': 'Weekly plan retains selection after restart',
                  'file': 'test/meal_plan_test.dart',
                },
              },
            ],
          },
        };
      }, boundary: key);
      expect(find.textContaining('Difference +1.5'), findsOneWidget);
      if (out != null)
        await t.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$out/diagnostics.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      await t.tap(find.text('Cursor'));
      await t.pumpAndSettle();
      expect(calls.last, {
        'key': 'demomeals',
        'action': 'source',
        'index': 0,
        'point': 0,
        'selected': 'demo',
        'editor': 'Cursor.exe',
        'directory': folder,
      });
      await t.tap(find.text('Create task'));
      await t.pumpAndSettle();
      expect(calls.last['action'], 'source');
      await t.tap(find.text('Create'));
      await t.pumpAndSettle();
      expect(find.textContaining('#42'), findsOneWidget);
      await t.tap(find.text('Just start this test'));
      await t.pumpAndSettle();
      expect(calls.last, {
        'key': 'demomeals',
        'action': 'rerun',
        'index': 0,
        'selected': 'demo',
        'directory': folder,
      });
      expect(find.text('Passed'), findsOneWidget);
    },
  );
}
