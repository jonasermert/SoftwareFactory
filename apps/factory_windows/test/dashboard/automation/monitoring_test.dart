import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/automation/activity.dart';
import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/automation/monitoring.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/preview_test.dart' show fixture;

const directory = '/work/demobooks';
const stamp = '2026-12-18T14:00:00Z';
Map<String, dynamic> row(
  String name,
  int passed,
  int failed, {
  bool plan = false,
}) => {
  'key': name.toLowerCase(),
  'repository': 'sample_apps/$name',
  'directory': '/work/$name',
  'passed': passed,
  'failed': failed,
  'cancelled': 0,
  'seconds': 22.5,
  'last': {
    'started': stamp,
    'status': failed == 0 ? 'passed' : 'failed',
    'mode': 'test',
    'commit': 'abc123456789',
  },
  if (plan)
    'plan': {
      'minutes': 60,
      'watch': 1,
      'mode': 'both',
      'branch': 'main',
      'due': DateTime.parse(stamp).millisecondsSinceEpoch ~/ 1000 + 3600,
    },
  if (plan)
    'dependencies': {
      'status': 'passed',
      'started': stamp,
      'packages': [
        {
          'name': 'demo_ui',
          'direct': true,
          'current': '1.0.0',
          'latest': '2.0.0',
          'resolvable': '1.5.0',
        },
      ],
    },
};

void main() {
  test('notices are scoped to new failure IDs', () {
    final feed = ActivityFeed();
    final initial = {'runs': [], 'tasks': []};
    final updated = {
      ...initial,
      'monitorAlerts': [
        {'id': 'one', 'key': 'demo', 'mode': 'test', 'started': stamp},
      ],
    };
    feed.compare(null, updated);
    expect(feed.unread, 0);
    feed.compare(initial, updated);
    feed.compare(updated, updated);
    expect(feed.items.single.monitor, isTrue);
    expect(feed.items.single.problem, isTrue);
  });
  for (final desktop in [false, true]) {
    testWidgets('scheduled runs on ${desktop ? "Windows" : "web"}', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1280, 1080);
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
      final data = jsonDecode(await fixture('snapshot', ''));
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FactoryApp(
            desktopSetup: desktop,
            transport: (path, body) async {
              if (path == 'snapshot') return jsonEncode(data);
              expect(path, 'monitor');
              final payload = jsonDecode(body);
              calls.add(payload);
              if (payload['action'] == 'preview')
                return jsonEncode({'branch': 'main', 'directory': directory});
              return jsonEncode({
                'tools': true,
                'rows': [
                  row('demobooks', 7, 0),
                  row('demomeals', 10, 1, plan: true),
                  row('demonested', 2, 0),
                ],
              });
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Projects'));
      await t.pumpAndSettle();
      await t.tap(find.text('Monitoring'));
      await t.pumpAndSettle();
      expect(find.text('95.0 %'), findsOneWidget);
      expect(calls.single['action'], 'status');
      if (out != null)
        await t.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$out/${desktop ? "windows" : "web"}-monitor.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      await t.ensureVisible(find.text('Setting up timetable').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Setting up timetable').first);
      await t.pumpAndSettle();
      expect(find.text('Branch · main'), findsOneWidget);
      await t.tap(find.text('30 min'));
      await t.tap(find.text('Check for new local commit'));
      await t.pumpAndSettle();
      await t.tap(find.text('Activate schedule'));
      await t.pumpAndSettle();
      expect(calls.last, {
        'key': 'demobooks',
        'directory': directory,
        'action': 'enable',
        'minutes': 30,
        'branch': 'main',
        'watch': true,
        'mode': 'both',
      });
      await t.tap(find.text('Package updates'));
      await t.pumpAndSettle();
      expect(find.text('demobooks'), findsNothing);
      await t.tap(find.textContaining('Update for'));
      await t.pumpAndSettle();
      expect(find.textContaining('demo_ui'), findsOneWidget);
      await t.tap(find.text('Deactivate schedule'));
      await t.pumpAndSettle();
      expect(calls.last['action'], 'disable');
    });
  }
  testWidgets('read-only narrow dashboard cannot schedule checks', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 820);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MonitoringPanel(
              desktop: false,
              request: (_, __) async => jsonEncode({
                'tools': false,
                'rows': [row('Demo', 0, 0)],
              }),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Setting up timetable'), findsNothing);
    expect(find.textContaining('disabled'), findsOneWidget);
  });
}
