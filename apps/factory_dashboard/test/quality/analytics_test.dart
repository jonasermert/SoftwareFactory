import '../support.dart';

import 'dart:async';
import 'dart:convert';

import 'package:factory_dashboard/quality/analytics.dart';

import 'analytics_fixture.dart';

void main() {
  final exports = <String, String>{};
  final calls = <dynamic>[];
  Future<void> start(
    Tester t, {
    String? project,
    double width = 1024,
    Future<String> Function()? source,
  }) async {
    await t.resize(width, 1900);
    await t.show(
      TestApp(
        home: ScrollArea(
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
    );
    await t.pump();
  }

  testDashboard('Narrow chart and worker comparison', (t) async {
    await start(t, width: 320);
    await t.tap(see.byKey(const ValueKey('2026-12-05')));
    await t.pump();
    expect(see.textContaining('2026-12-05'), findsOneComponent);
    await t.tap(see.text('Duration'));
    await t.pump();
    expect(see.text('Ø Seconds'), findsOneComponent);
    await t.tap(see.text('Worker'));
    await t.pump();
    expect(see.text('qa'), findsOneComponent);
  });
  testDashboard('Period, project and both exports', (t) async {
    await start(t, project: 'demobutton');
    await t.tap(see.text('Weeks'));
    await t.pump();
    expect(calls.last, {'unit': 'week', 'project': 'demobutton'});
    await t.tap(see.text('CSV'));
    await t.tap(see.text('JSON'));
    final expected = jsonDecode(
      sampleAnalytics(unit: 'week', project: 'demobutton'),
    );
    expect(exports['csv'], expected['csv']);
    expect(exports['csv'], isNot(contains('demoexpenses')));
    expect(jsonDecode(exports['json']!), expected['report']);
  });
  testDashboard('a mismatched CSV cannot be exported and a retry recovers', (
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
    await t.pump();
    expect(see.text('CSV'), findsNothing);
    expect(see.text('JSON'), findsNothing);
    expect(
      see.text('Analysis not available. Please retrieve.'),
      findsOneComponent,
    );
    failed = false;
    await t.tap(see.byTooltip('Update analysis'));
    await t.pump();
    await t.tap(see.text('CSV'));
    expect(exports['csv'], jsonDecode(sampleAnalytics())['csv']);
  });

  testDashboard('a login error and an empty timeline never break the panel', (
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
    await t.pump();
    failed = false;
    await t.tap(see.byTooltip('Update analysis'));
    await t.pump();
    expect(see.text('CSV'), findsNothing);
  });
  testDashboard('Project change discards stale responses', (t) async {
    final pending = Completer<String>();
    await start(t, source: () => pending.future);
    await start(
      t,
      project: 'demobutton',
      source: () async => sampleAnalytics(project: 'demobutton', empty: true),
    );
    pending.complete(sampleAnalytics());
    await t.pump();
    expect(see.textContaining('No runs'), findsOneComponent);
    expect(see.text('Duration'), findsNothing);
  });
}
