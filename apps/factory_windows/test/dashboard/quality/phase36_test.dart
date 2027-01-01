import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/automation/service_status.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'preview_test.dart' show fixture;

String status() => jsonEncode({
  'at': '2026-12-19T10:00:00Z',
  'stored': true,
  'components': {
    'api': true,
    'board': true,
    'catalog': true,
    'flutter': true,
    'reports': true,
    'scheduler': null,
  },
  'history': {
    for (final k in ['api', 'board', 'catalog', 'reports', 'flutter'])
      k: {
        for (int i = 0; i < 80; i++)
          DateTime.utc(
            2026,
            12,
            19,
          ).subtract(Duration(days: i)).toIso8601String().substring(0, 10): [
            k == 'board' && i == 1 ? 85 : 100,
            100,
          ],
      },
  },
  'incidents': [
    {'component': 'board', 'start': 1797590400, 'end': 1797591300},
  ],
});
Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  for (final desktop in [false, true]) {
    testWidgets(
      'Dependency comparison and explicit approval (desktop=$desktop)',
      (t) async {
        await t.binding.setSurfaceSize(Size(desktop ? 1240 : 840, 920));
        addTearDown(() => t.binding.setSurfaceSize(null));
        final actions = <String>[];
        await t.pumpWidget(
          FactoryApp(
            desktopSetup: desktop,
            transport: (path, body) async {
              if (path == 'snapshot') return fixture(path, body);
              expect(path, 'overview');
              final data = jsonDecode(body);
              actions.add(data['action']);
              if (data['action'] == 'packages')
                return jsonEncode({
                  'tools': true,
                  'projects': [
                    for (final name in ['demobutton', 'demoexpenses'])
                      {
                        'key': name,
                        'repository': 'owner/$name',
                        'directory': '/work/$name',
                        'packages': [
                          {
                            'name': 'http',
                            'current': name == 'demobutton' ? '1.4.0' : '1.5.0',
                            'constraint': '^1.0.0',
                            'resolvable': '1.6.0',
                            'latest': '1.6.0',
                            'dev': false,
                          },
                        ],
                      },
                  ],
                });
              if (data['action'] == 'preparePackage') {
                expect(data['package'], 'http');
                expect(data['key'], 'demobutton');
                return '{"id":"demo","state":"test"}';
              }
              expect(data['id'], 'demo');
              return jsonEncode({
                'id': 'demo',
                'state': data['action'] == 'applyPackage' ? 'applied' : 'ready',
                'changes': [
                  {'name': 'http', 'before': '1.4.0', 'after': '1.6.0'},
                ],
              });
            },
          ),
        );
        await t.pumpAndSettle();
        await tap(t, find.text('Projects'));
        await tap(t, find.text('Packages'));
        await tap(t, find.text('Version differences'));
        expect(find.text('Checking for updates'), findsNWidgets(2));
        await tap(t, find.text('Checking for updates').first);
        await tap(t, find.text('Starting test'));
        await t.pump(const Duration(seconds: 1));
        await t.pumpAndSettle();
        expect(find.text('http · 1.4.0 → 1.6.0'), findsOneWidget);
        expect(actions.contains('applyPackage'), isFalse);
        await tap(t, find.text('Take over the lock file'));
        expect(actions.last, 'applyPackage');
        await tap(t, find.text('Close'));
        expect(actions.last, 'packages');
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets('Status link works before login and refreshes on a phone', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => t.binding.setSurfaceSize(null));
    int n = 0;
    await t.pumpWidget(
      FactoryApp(
        transport: (path, body) async {
          if (path == 'snapshot') return '{"error":"login"}';
          expect(path, 'status');
          n++;
          if (n > 1) throw const FormatException();
          return status();
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('System status'));
    expect(find.text('All tested systems work'), findsOneWidget);
    expect(find.text('99.81 %'), findsOneWidget);
    final banner = find
        .ancestor(
          of: find.text("All tested systems work"),
          matching: find.byType(Container),
        )
        .first;
    expect(
      (t.widget<Container>(banner).decoration as BoxDecoration).color,
      green,
    );
    expect(
      t.widget<Text>(find.text("All tested systems work")).style?.color,
      panel,
    );
    await t.pump(const Duration(seconds: 61));
    await t.pumpAndSettle();
    expect(find.text('Status not achievable'), findsOneWidget);
    await tap(t, find.byTooltip('To the Factory'));
    expect(find.text('Sign in'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Dashboard footer links to a standalone status page', (t) async {
    await t.binding.setSurfaceSize(const Size(1300, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      FactoryApp(
        transport: (path, body) async =>
            path == 'status' ? status() : await fixture(path, body),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('System status'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, find.text('System status'));
    expect(find.byType(ServiceStatusPage), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Task database · Resolved'),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ServiceStatusPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Task database · Resolved'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Status preview with example measurements', (t) async {
    final dir = kIsWeb ? null : Platform.environment['STATUS_PREVIEW'];
    if (dir == null) return;
    await t.binding.setSurfaceSize(const Size(940, 1610));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.runAsync(() async {
      for (final font in ['Geist', 'GeistMono', 'MaterialIcons']) {
        final path = font == 'MaterialIcons'
            ? 'fonts/MaterialIcons-Regular.otf'
            : 'assets/fonts/$font.ttf';
        await (FontLoader(font)..addFont(rootBundle.load(path))).load();
      }
    });
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: factoryTheme(),
          home: ServiceStatusPage(request: (_, _) async => status()),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$dir/status-demo.png')
          .writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
    await t.pumpWidget(const SizedBox());
  });
}
