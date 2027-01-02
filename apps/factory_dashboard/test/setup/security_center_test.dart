import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/automation/activity.dart';
import 'package:factory_dashboard/dashboard.dart';
import 'package:factory_dashboard/setup/security_center.dart';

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
Future<void> tap(Tester t, Finder f) async {
  await t.pump();
  await t.tap(f);
  await t.pump();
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
  for (final width in [850.0, 1250.0]) {
    testDashboard('Admin filters CVEs and requests guarded preview at $width', (
      t,
    ) async {
      await t.resize(width, 1050);
      final calls = <Map>[];
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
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
      await t.pump();
      await tap(t, see.text('Projects'));
      await tap(t, see.text('Security'));
      expect(see.text('Security Center'), findsOneComponent);
      expect(see.text('child · 1.0.0'), findsOneComponent);
      await tap(t, see.text('With CVE'));
      expect(see.text('child · 1.0.0'), findsNothing);
      await tap(t, see.text('Checking security update'));
      await tap(t, see.text('Starting test'));
      expect(calls.last['security'], true);
      expect(calls.last['package'], 'demo');
      expect(see.textContaining('No takeover'), findsOneComponent);
      expect(see.text('Take over the lock file'), findsNothing);
      await t.show(const SizedBox());
    });
  }
  testDashboard(
    'malformed reports clear previous actions and allow a safe retry',
    (t) async {
      String reply = results();
      final actions = <String>[];
      await t.show(
        TestApp(
          home: ScrollArea(
            child: SecurityCenter(
              request: (_, raw) async {
                actions.add(jsonDecode(raw)['action']);
                return reply;
              },
            ),
          ),
        ),
      );
      await t.pump();
      final update = see.text('Checking security update');
      final retry = see.text('Refresh OSV');
      expect(update, findsOneComponent);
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
        expect(
          see.text('Test not achievable. Please try again.'),
          findsOneComponent,
        );
        expect(update, findsNothing);
        expect(see.textContaining('No known hits'), findsNothing);
      }
      reply = results();
      await tap(t, retry);
      expect(update, findsOneComponent);
      expect(actions, ['security', ...List.filled(7, 'securityRefresh')]);
      await t.show(const SizedBox());
    },
  );

  testDashboard(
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

      await t.show(
        TestApp(
          home: ScrollArea(child: SecurityCenter(request: request)),
        ),
      );
      await t.pump();
      final update = see.withText(FilledButton, 'Checking security update');
      expect(t.component<FilledButton>(update).onPressed, isNull);
      await tap(t, see.text('Refresh OSV'));
      expect(t.component<FilledButton>(update).onPressed, isNotNull);
      await tap(t, update);
      expect(calls.map((entry) => entry['action']), [
        'security',
        'securityRefresh',
      ]);
      await tap(t, see.text('Starting test'));
      expect(calls.last, {
        'action': 'preparePackage',
        'key': 'demobutton',
        'directory': '/demo',
        'package': 'demo',
        'offline': false,
        'security': true,
      });
      expect(see.text('demo · 1.0.0 → 1.2.0'), findsOneComponent);
      expect(see.text('Take over the lock file'), findsOneComponent);
      await tap(t, see.text('Close'));
      expect(calls.map((entry) => entry['action']), [
        'security',
        'securityRefresh',
        'preparePackage',
        'securityStatus',
      ]);
      expect(t.component<FilledButton>(update).onPressed, isNull);
      expect(see.text('Take over the lock file'), findsNothing);
      await t.show(const SizedBox());
    },
  );

  testDashboard('Unavailable feed disables updates on narrow screens', (
    t,
  ) async {
    await t.resize(340, 780);
    await t.show(
      TestApp(
        home: ScrollArea(
          child: SecurityCenter(request: (_, _) async => results(cached: true)),
        ),
      ),
    );
    await t.pump();
    expect(see.textContaining('OSV not available'), findsOneComponent);
    expect(
      t
          .component<FilledButton>(
            see.withText(FilledButton, 'Checking security update'),
          )
          .onPressed,
      isNull,
    );
    await t.show(const SizedBox());
  });
}
