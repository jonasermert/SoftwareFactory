import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/automation/activity.dart';
import 'package:factory_dashboard/dashboard.dart';
import 'package:factory_dashboard/automation/monitoring.dart';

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
  for (final width in [840.0, 1280.0]) {
    testDashboard('scheduled runs at $width', (t) async {
      await t.resize(width, 1080);
      final calls = <Map>[];
      final data = jsonDecode(await fixture('snapshot', ''));
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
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
      );
      await t.pump();
      await t.tap(see.text('Projects'));
      await t.pump();
      await t.tap(see.text('Monitoring'));
      await t.pump();
      expect(see.text('95.0 %'), findsOneComponent);
      expect(calls.single['action'], 'status');
      await t.pump();
      await t.tap(see.text('Setting up timetable').first);
      await t.pump();
      expect(see.text('Branch · main'), findsOneComponent);
      await t.tap(see.text('30 min'));
      await t.tap(see.text('Check for new local commit'));
      await t.pump();
      await t.tap(see.text('Activate schedule'));
      await t.pump();
      expect(calls.last, {
        'key': 'demobooks',
        'directory': directory,
        'action': 'enable',
        'minutes': 30,
        'branch': 'main',
        'watch': true,
        'mode': 'both',
      });
      await t.tap(see.text('Package updates'));
      await t.pump();
      expect(see.text('demobooks'), findsNothing);
      await t.tap(see.textContaining('Update for'));
      await t.pump();
      expect(see.textContaining('demo_ui'), findsOneComponent);
      await t.tap(see.text('Deactivate schedule'));
      await t.pump();
      expect(calls.last['action'], 'disable');
    });
  }
  testDashboard('read-only narrow dashboard cannot schedule checks', (t) async {
    await t.resize(360, 820);
    await t.show(
      TestApp(
        home: ScrollArea(
          child: MonitoringPanel(
            request: (_, __) async => jsonEncode({
              'tools': false,
              'rows': [row('Demo', 0, 0)],
            }),
          ),
        ),
      ),
    );
    await t.pump();
    expect(see.text('Setting up timetable'), findsNothing);
    expect(see.textContaining('disabled'), findsOneComponent);
  });
}
