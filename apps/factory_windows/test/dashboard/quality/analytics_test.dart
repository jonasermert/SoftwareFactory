import 'dart:async';
import 'dart:convert';

import 'package:factory_windows/dashboard/quality/analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'analytics_fixture.dart';

void main() {
  final exports = <String, String>{};
  final calls = <dynamic>[];
  Future<void> start(
    WidgetTester t, {
    String? project,
    double width = 1024,
    Future<String> Function()? source,
  }) async {
    await t.binding.setSurfaceSize(Size(width, 1900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnalyticsPanel(
              project: project,
              request: (path, body) async {
                expect(path, 'analytics');
                calls.add(jsonDecode(body));
                if (source != null) return source();
                return sampleAnalytics(
                  unit: calls.last['unit'],
                  project: project,
                );
              },
              save: (format, data) => exports[format] = data,
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('Narrow chart and worker comparison', (t) async {
    await start(t, width: 320);
    await t.tap(find.byKey(const ValueKey('2026-12-05')));
    await t.pumpAndSettle();
    expect(find.textContaining('2026-12-05'), findsOneWidget);
    await t.tap(find.text('Duration'));
    await t.pumpAndSettle();
    expect(find.text('Ø Seconds'), findsOneWidget);
    await t.tap(find.text('Worker'));
    await t.pumpAndSettle();
    expect(find.text('qa'), findsOneWidget);
  });
  testWidgets('Period, project and both exports', (t) async {
    await start(t, project: 'demobutton');
    await t.tap(find.text('Weeks'));
    await t.pumpAndSettle();
    expect(calls.last, {'unit': 'week', 'project': 'demobutton'});
    await t.tap(find.text('CSV'));
    await t.tap(find.text('JSON'));
    final expected = jsonDecode(
      sampleAnalytics(unit: 'week', project: 'demobutton'),
    );
    expect(exports['csv'], expected['csv']);
    expect(exports['csv'], isNot(contains('demoexpenses')));
    expect(jsonDecode(exports['json']!), expected['report']);
  });
  testWidgets('a mismatched CSV cannot be exported and a retry recovers', (
    t,
  ) async {
    var failed = true;
    await start(
      t,
      source: () async {
        final result = jsonDecode(sampleAnalytics());
        if (failed) result['csv'] = 'another report';
        return jsonEncode(result);
      },
    );
    await t.pumpAndSettle();
    expect(find.text('CSV'), findsNothing);
    expect(find.text('JSON'), findsNothing);
    expect(
      find.text('Analysis not available. Please retrieve.'),
      findsOneWidget,
    );
    failed = false;
    await t.tap(find.byTooltip('Update analysis'));
    await t.pumpAndSettle();
    await t.tap(find.text('CSV'));
    expect(exports['csv'], jsonDecode(sampleAnalytics())['csv']);
  });

  testWidgets('a login error and an empty timeline never break the panel', (
    t,
  ) async {
    var failed = true;
    await start(
      t,
      source: () async {
        if (failed) return '{"error":"login"}';
        final result = jsonDecode(sampleAnalytics());
        result['report']['timeline'] = {};
        return jsonEncode(result);
      },
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    failed = false;
    await t.tap(find.byTooltip('Update analysis'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('CSV'), findsNothing);
  });
  testWidgets('Project change discards stale responses', (t) async {
    final pending = Completer<String>();
    await start(t, source: () => pending.future);
    await start(
      t,
      project: 'demobutton',
      source: () async => sampleAnalytics(project: 'demobutton', empty: true),
    );
    pending.complete(sampleAnalytics());
    await t.pumpAndSettle();
    expect(find.textContaining('No runs'), findsOneWidget);
    expect(find.text('Duration'), findsNothing);
  });
}
