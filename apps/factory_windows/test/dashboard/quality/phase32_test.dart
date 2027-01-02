import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:factory_windows/dashboard/platform/desktop_engine.dart';
import 'package:factory_windows/dashboard/quality/flutter_bench.dart';
import 'package:factory_windows/dashboard/platform/native_hooks.dart';

import 'checks_test.dart' show start, sample;

Future<void> setup(WidgetTester t) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(1100, 900);
  addTearDown(t.view.reset);
  if (Platform.environment['FACTORY_PREVIEWS'] != null)
    await t.runAsync(() async {
      for (final name in ['Geist', 'GeistMono', 'MaterialIcons']) {
        final path = name == 'MaterialIcons'
            ? 'fonts/MaterialIcons-Regular.otf'
            : 'assets/fonts/$name.ttf';
        await (FontLoader(name)..addFont(rootBundle.load(path))).load();
      }
    });
}

Future<void> capture(WidgetTester t, GlobalKey key, String name) async {
  final dir = Platform.environment['FACTORY_PREVIEWS'];
  if (dir != null)
    await t.runAsync(() async {
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage();
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      img.dispose();
    });
}

void main() {
  testWidgets(
    'Bench filters models, ranks by cost and only opens fixed Flutter links',
    (t) async {
      await setup(t);
      final key = GlobalKey();
      String? url;
      launchLink = (s) => url = s;
      addTearDown(() => launchLink = null);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: factoryTheme(),
            home: const Scaffold(body: FlutterBench()),
          ),
        ),
      );
      await t.pumpAndSettle();
      await capture(t, key, 'flutter-bench');
      expect(find.textContaining('22 OF 22'), findsOneWidget);
      await t.tap(find.widgetWithText(ChoiceChip, 'Costs'));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('GPT-6 Luna medium')).dy,
        lessThan(t.getTopLeft(find.text('GPT-6 Luna max')).dy),
      );
      await t.enterText(find.byType(TextField), 'Astra');
      await t.pumpAndSettle();
      expect(find.textContaining('2 OF 22'), findsOneWidget);
      await t.tap(find.text('Methodology'));
      expect(url, 'https://flutter.dev/flutterbench/methodology');
      expect(allowedGithubLink(url!), isTrue);
      expect(allowedGithubLink('$url?redirect=example.com'), isFalse);
      t.view.physicalSize = const Size(380, 740);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('repair preview can be dismissed, applied and undone', (t) async {
    await setup(t);
    final key = GlobalKey();
    final calls = <Map>[];
    bool applied = false;
    await start(t, (p) async {
      calls.add(p);
      switch (p['action']) {
        case 'repairPreview':
          return {
            'file': 'lib/meal_plan.dart',
            'line': 42,
            'mode': 'test',
            'context': '  40  int totalMeals(List<Meal> meals) {\n  41    final saved = meals.where((meal) => meal.saved);\n  42    return saved.length - 1;\n  43  }',
            'changes': '-  return saved.length;\n+  return saved.length - 1;',
            'baseline': {'commit': 'aa123456789', 'changes': 0},
            'proposals': [
              {
                'label': 'Line from the previous commit',
                'token': 'proposal',
                'before': '  return saved.length - 1;',
                'after': '  return saved.length;',
              },
            ],
          };
        case 'repairApply':
          applied = true;
          return {'applied': true, 'started': true};
        case 'repairUndo':
          applied = false;
          return {'undone': true};
      }
      if (applied)
        return {
          'history': [sample],
          'undo': {
            'id': 'undo',
            'directory': sample['directory'],
            'file': 'lib/meal_plan.dart',
            'line': 42,
          },
        };
      return {
        'history': [
          {...sample, 'status': 'failed', 'code': 1},
        ],
        'diagnosis': {
          'id': 'demo',
          'findings': [
            {
              'category': 'Expectations injured',
              'title': 'Counting stored meals',
              'hint': 'Check the calculation in the application code.',
              'locations': [
                {'file': 'lib/meal_plan.dart', 'line': 42, 'column': 5},
              ],
            },
          ],
        },
      };
    }, boundary: key);
    Future<void> tap(String value) async {
      await t.tap(find.text(value));
      await t.pumpAndSettle();
    }

    await tap('Checking for repairs');
    await capture(t, key, 'repair');
    await tap('Changes since aa123456');
    expect(find.textContaining('-  return saved.length;'), findsOneWidget);
    await t.tap(find.byTooltip('Close').last);
    await t.pumpAndSettle();
    expect(calls.last['action'], 'repairPreview');
    await tap('Checking for repairs');
    await tap('Apply and check');
    expect(calls[calls.length - 2]['token'], 'proposal');
    await tap('Repair reversed');
    await tap('Reset');
    expect(calls[calls.length - 2]['token'], 'undo');
    expect(find.text('Reset repairs.'), findsOneWidget);
  });
}
