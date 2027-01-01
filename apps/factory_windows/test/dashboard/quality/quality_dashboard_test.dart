import 'dart:convert';

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/quality/quality_dashboard.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'preview_test.dart' show fixture;

const meta = {
  'started': '2026-12-19T10:00:00Z',
  'commit': 'abc123456789',
  'status': 'passed',
};
Map<String, dynamic> project(String name, {bool rated = false}) => {
  'key': name,
  'repository': 'owner/$name',
  'directory': '/work/$name',
  'score': rated ? 94 : null,
  'reasons': rated ? [] : ['Open analysis'],
  'coverage': rated ? {...meta, 'covered': 4, 'total': 5, 'minimum': 90} : null,
  'checks': rated ? {'test': meta, 'analyze': meta} : {},
  'debt': rated
      ? [
          {'id': 7, 'title': 'Separate state'},
        ]
      : [],
  'days': rated
      ? {
          '2026-12-19': {'failed': 1, 'passed': 2, 'other': 0},
        }
      : {},
  'packages': rated
      ? {
          ...meta,
          'count': 1,
          'names': ['sample_package'],
        }
      : null,
  'findings': rated
      ? {'error': 0, 'warning': 2, 'info': 3, 'truncated': false}
      : null,
};
String response() => jsonEncode({
  'today': '2026-12-19',
  'rows': [project('demoexpenses'), project('demobutton', rated: true)],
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
      'Portfolio on desktop=$desktop ranks, filters and measures coverage',
      (t) async {
        await t.binding.setSurfaceSize(const Size(1240, 970));
        addTearDown(() => t.binding.setSurfaceSize(null));
        final calls = <Map>[];
        await t.pumpWidget(
          FactoryApp(
            desktopSetup: desktop,
            transport: (path, body) async {
              if (path == 'snapshot') return fixture(path, body);
              final payload = jsonDecode(body);
              if (path == 'checks') {
                calls.add(payload);
                return '{"history":[]}';
              }
              expect(path, 'overview');
              expect(payload['action'], 'quality');
              return response();
            },
          ),
        );
        await t.pumpAndSettle();
        await tap(t, find.text('Projects'));
        await tap(t, find.text('Quality'));
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('#1 · demobutton'), findsOneWidget);
        expect(find.textContaining('Without rank'), findsOneWidget);
        await tap(t, find.text('Debt tickets'));
        expect(find.textContaining('Without rank'), findsNothing);
        await tap(t, find.text('#1 · demobutton'));
        expect(find.text('#7 · Separate state'), findsOneWidget);
        expect(find.text('sample_package'), findsOneWidget);
        await tap(t, find.text('Testing and test coverage'));
        await tap(t, find.text('Test coverage'));
        expect(calls.last['mode'], 'coverage');
        expect(calls.last['key'], 'demobutton');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets('Narrow view supports retry and an expanded 30-day heatmap', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(340, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    int n = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: QualityDashboard(
              desktop: false,
              navigate: (_, _) {},
              request: (_, _) async {
                if (n++ == 0) throw const FormatException();
                return jsonEncode({
                  'today': '2026-12-19',
                  'rows': [
                    for (int i = 0; i < 12; i++)
                      project('project-$i', rated: true),
                  ],
                });
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('Reloading quality'));
    await tap(t, find.text('30 Days'));
    await tap(t, find.text('All 12 Projects in the Heatmap'));
    expect(find.text('Only the first 10 Displays'), findsOneWidget);
    expect(find.text('×'), findsNWidgets(12));
    expect(t.takeException(), isNull);
  });
}
