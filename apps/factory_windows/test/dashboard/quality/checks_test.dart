import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/quality/checks.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const folder = r'C:\Users\You\IdeaProjects\demomeals';
final sample = {
  'id': 'demo',
  'mode': 'test',
  'branch': 'feature/meal-plan',
  'directory': folder,
  'started': '2026-12-18T13:40:00Z',
  'commit': 'd05c9e8f351619f60bb34da1acae37ca415d7e16',
  'changes': 2,
  'seconds': 4.7,
  'code': 0,
  'status': 'passed',
};
final older = {
  ...sample,
  'mode': 'analyze',
  'id': 'old',
  'commit': 'aa12345678901234567890123456789012345678',
  'changes': 0,
  'seconds': 3.2,
};
Future<void> start(
  WidgetTester t,
  Future<Map> Function(Map) reply, {
  GlobalKey? boundary,
  String? directory = folder,
}) async {
  await t.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: factoryTheme(),
        home: Scaffold(
          body: ChecksDialog(
            project: 'demomeals',
            name: 'demomeals',
            directory: directory,
            request: (path, body) async {
              expect(path, 'checks');
              return jsonEncode(await reply(jsonDecode(body)));
            },
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('status retry keeps the selected run and separates live output', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(1100, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final calls = <Map>[];
    await start(t, (payload) async {
      calls.add(payload);
      if (calls.length == 3) {
        return {
          'active': {
            ...sample,
            'id': 'running',
            'status': 'running',
            'output': 'Still running',
          },
          'history': [],
          'error': 'storage',
        };
      }
      if (calls.length == 4) {
        return {'active': null, 'history': [], 'error': 'storage'};
      }
      return {
        'history': [sample, older],
        'output': payload['selected'] == 'old'
            ? 'Selected analysis'
            : 'Latest result',
        if (calls.length < 3) 'startIssue': 'sdk',
      };
    });
    final old = find.text('flutter analyze · Passed');
    await t.ensureVisible(old);
    await t.pumpAndSettle();
    await t.tap(old);
    await t.pumpAndSettle();
    expect(find.text('Selected analysis'), findsOneWidget);
    await t.ensureVisible(find.text('Refresh'));
    await t.pumpAndSettle();
    await t.tap(find.text('Refresh'));
    await t.pump();
    expect(find.text('Still running'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 700));
    await t.pumpAndSettle();
    expect(find.text('Still running'), findsNothing);
    expect(find.text('Selected analysis'), findsOneWidget);
    await t.tap(find.text('Refresh'));
    await t.pumpAndSettle();
    expect(calls, hasLength(5));
    for (final request in calls.skip(1)) {
      expect(request, {
        'action': 'status',
        'key': 'demomeals',
        'selected': 'old',
      });
    }
    expect(find.text('Selected analysis'), findsOneWidget);
  });

  testWidgets('a failed SDK refresh keeps the last output and blocks starts', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(1100, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var requests = 0;
    await start(t, (payload) async {
      expect(payload, {'action': 'status', 'key': 'demomeals'});
      requests++;
      return switch (requests) {
        1 => {
          'history': [],
          'startIssue': 'sdk',
          'output': 'Previous test run',
        },
        2 => {'active': null, 'history': [], 'error': 'storage'},
        3 => {'history': 'invalid'},
        _ => {'history': [], 'output': 'Previous test run'},
      };
    });
    final launch = find.widgetWithText(FilledButton, 'flutter test');
    for (final message in ['PATH', 'profile folders', 'local engine']) {
      expect(find.textContaining(message), findsOneWidget);
      expect(find.text('Previous test run'), findsOneWidget);
      expect(t.widget<FilledButton>(launch).onPressed, isNull);
      await t.tap(find.text('Refresh'));
      await t.pumpAndSettle();
    }
    expect(requests, 4);
    expect(find.text('Refresh'), findsNothing);
    expect(t.widget<FilledButton>(launch).onPressed, isNotNull);
  });

  testWidgets(
    'manual start, live output, bound cancellation and persisted result',
    (t) async {
      final calls = <Map>[];
      await start(t, (payload) async {
        calls.add(payload);
        if (calls.length == 1) return {'history': []};
        if (payload['action'] == 'cancel')
          return {
            'history': [
              {...sample, 'status': 'cancelled', 'code': null},
            ],
            'output': 'Stopped',
          };
        return {
          'history': [],
          'busy': 'demomeals',
          'active': {
            ...sample,
            'status': 'running',
            'code': null,
            'output': calls.length == 2 ? 'Start' : 'Live',
          },
        };
      });
      expect(calls.single['action'], 'status');
      await t.tap(find.text('flutter test'));
      await t.pump();
      expect(calls.last, {
        'key': 'demomeals',
        'action': 'start',
        'mode': 'test',
        'directory': folder,
      });
      expect(find.text('Start'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 800));
      await t.pump();
      expect(find.text('Live'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(calls.last['id'], 'demo');
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Stopped'), findsOneWidget);
    },
  );

  testWidgets('missing SDK gives actionable feedback', (t) async {
    await start(
      t,
      (payload) async =>
          payload['action'] == 'start' ? {'error': 'sdk'} : {'history': []},
    );
    await t.tap(find.text('flutter analyze'));
    await t.pumpAndSettle();
    expect(find.textContaining('PATH'), findsOneWidget);
  });

  testWidgets(
    'history accessible with missing checkout and selection by commit',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1100, 1000);
      addTearDown(t.view.reset);
      await start(
        t,
        (payload) async => {
          'history': [sample, older],
          'output': payload['selected'] == 'old'
              ? 'No issues found!'
              : 'All tests passed!',
        },
        directory: null,
      );
      expect(find.textContaining('Checkout not available'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'aa123');
      await t.pumpAndSettle();
      expect(find.text('flutter test · Passed'), findsNothing);
      await t.tap(find.text('flutter analyze · Passed'));
      await t.pumpAndSettle();
      expect(find.text('No issues found!'), findsOneWidget);
    },
  );

  testWidgets('completed check preview', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1040, 940);
    addTearDown(t.view.reset);
    final out = kIsWeb ? null : Platform.environment['FACTORY_PREVIEWS'];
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
    await start(
      t,
      (payload) async => {
        'history': [sample, older],
        'output': '00:00 +0: loading test/meal_plan_test.dart\n00:01 +0: Adds a meal to the weekly plan\n00:02 +1: Keeps selections after restart\n00:04 +2: All tests passed!',
      },
      boundary: key,
    );
    expect(find.text('Passed'), findsOneWidget);
    if (out != null)
      await t.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$out/windows-checks.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
  });
}
