import 'dart:convert';

import 'package:factory_windows/dashboard/automation/activity.dart';
import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/setup/security_center.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/preview_test.dart' show fixture;

const finding = {
  'name': 'demo',
  'version': '1.0.0',
  'cves': ['CVE-2000-0000'],
  'id': 'GHSA-demo-advisory',
  'severity': 'HIGH',
  'summary': 'Test message',
  'direct': true,
  'upgradable': true,
  'fixed': ['1.2.0'],
};
String results({bool cached = false}) => jsonEncode({
  'tools': true,
  'status': cached ? 'cached' : 'current',
  'running': false,
  'stale': cached,
  'scanned': '2026-12-19T10:00:00Z',
  'fetched': '2026-12-19T09:00:00Z',
  'rows': [
    {
      'key': 'demobutton',
      'repository': 'owner/demobutton',
      'directory': '/demo',
      'checked': 8,
      'skipped': 2,
      'findings': [
        finding,
        {
          ...finding,
          'name': 'child',
          'direct': false,
          'upgradable': false,
          'cves': [],
          'severity': 'LOW',
          'id': 'GHSA-demo-child',
        },
      ],
    },
  ],
});
Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  test('Initial security alerts, stable IDs and role removal', () {
    final feed = ActivityFeed();
    final Map initial = {
      'tasks': [],
      'runs': [],
      'securityAlerts': [
        {
          'id': 'one',
          'key': 'demo',
          'package': 'sample',
          'advisory': 'GHSA-demo',
          'severity': 'HIGH',
        },
      ],
    };
    feed.compare(null, initial);
    feed.compare(initial, initial);
    expect(feed.items.single.security, isTrue);
    expect(feed.items.single.problem, isTrue);
    feed.compare(initial, {'runs': [], 'tasks': []});
    expect(feed.items, isEmpty);
  });
  for (final desktop in [false, true]) {
    testWidgets(
      'Admin filters CVEs and requests guarded preview on desktop=$desktop',
      (t) async {
        await t.binding.setSurfaceSize(Size(desktop ? 1250 : 850, 1050));
        addTearDown(() => t.binding.setSurfaceSize(null));
        final calls = <Map>[];
        await t.pumpWidget(
          FactoryApp(
            desktopSetup: desktop,
            transport: (path, body) async {
              if (path == 'snapshot') return fixture(path, body);
              expect(path, 'overview');
              final data = jsonDecode(body);
              calls.add(data);
              if (data['action'] == 'preparePackage')
                return '{"state":"securityBlocked","id":"job"}';
              return results();
            },
          ),
        );
        await t.pumpAndSettle();
        await tap(t, find.text('Projects'));
        await tap(t, find.text('Security'));
        expect(find.text('Security Center'), findsOneWidget);
        expect(find.text('child · 1.0.0'), findsOneWidget);
        await tap(t, find.text('With CVE'));
        expect(find.text('child · 1.0.0'), findsNothing);
        await tap(t, find.text('Checking security update'));
        await tap(t, find.text('Starting test'));
        expect(calls.last['security'], true);
        expect(calls.last['package'], 'demo');
        expect(find.textContaining('No takeover'), findsOneWidget);
        expect(find.text('Take over the lock file'), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'malformed reports clear previous actions and allow a safe retry',
    (t) async {
      String reply = results();
      final actions = <String>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SecurityCenter(
                request: (_, raw) async {
                  actions.add(jsonDecode(raw)['action']);
                  return reply;
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final update = find.text('Checking security update');
      final retry = find.text('Refresh OSV');
      expect(update, findsOneWidget);
      for (final corrupt in <void Function(Map)>[
        (data) => data['rows'][0]['findings'][0].remove('fixed'),
        (data) => data['rows'][0]['findings'][0].remove('summary'),
        (data) => data['rows'][0]['findings'][1]['cves'] = 'bad',
        (data) => data['rows'][0]['directory'] = '',
        (data) => data['scanned'] = 'yesterday',
        (data) => data['rows'] = [null],
      ]) {
        final report = jsonDecode(results()) as Map;
        corrupt(report);
        reply = jsonEncode(report);
        await tap(t, retry);
        expect(t.takeException(), isNull);
        expect(
          find.text('Test not achievable. Please try again.'),
          findsOneWidget,
        );
        expect(update, findsNothing);
        expect(find.textContaining('No known hits'), findsNothing);
      }
      reply = results();
      await tap(t, retry);
      expect(update, findsOneWidget);
      expect(actions, ['security', ...List.filled(7, 'securityRefresh')]);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'only fresh results permit a preview and closing never applies it',
    (t) async {
      final calls = <Map>[];
      Future<String> request(String path, String raw) async {
        expect(path, 'overview');
        final body = jsonDecode(raw) as Map;
        calls.add(body);
        return switch (body['action']) {
          'security' || 'securityStatus' => results(cached: true),
          'securityRefresh' => results(),
          'preparePackage' => jsonEncode({
            'id': 'preview',
            'state': 'ready',
            'changes': [
              {'name': 'demo', 'before': '1.0.0', 'after': '1.2.0'},
            ],
          }),
          _ => fail('Unexpected mutation'),
        };
      }

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SecurityCenter(request: request),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final update = find.widgetWithText(
        FilledButton,
        'Checking security update',
      );
      expect(t.widget<FilledButton>(update).onPressed, isNull);
      await tap(t, find.text('Refresh OSV'));
      expect(t.widget<FilledButton>(update).onPressed, isNotNull);
      await tap(t, update);
      expect(calls.map((entry) => entry['action']), [
        'security',
        'securityRefresh',
      ]);
      await tap(t, find.text('Starting test'));
      expect(calls.last, {
        'action': 'preparePackage',
        'key': 'demobutton',
        'directory': '/demo',
        'package': 'demo',
        'offline': false,
        'security': true,
      });
      expect(find.text('demo · 1.0.0 → 1.2.0'), findsOneWidget);
      expect(find.text('Take over the lock file'), findsOneWidget);
      await tap(t, find.text('Close'));
      expect(calls.map((entry) => entry['action']), [
        'security',
        'securityRefresh',
        'preparePackage',
        'securityStatus',
      ]);
      expect(t.widget<FilledButton>(update).onPressed, isNull);
      expect(find.text('Take over the lock file'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Unavailable feed disables updates on narrow screens', (t) async {
    await t.binding.setSurfaceSize(const Size(340, 780));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SecurityCenter(
              request: (_, _) async => results(cached: true),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('OSV not available'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Checking security update'),
          )
          .onPressed,
      isNull,
    );
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
