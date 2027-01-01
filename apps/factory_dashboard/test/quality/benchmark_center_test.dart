import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/automation/activity.dart';
import 'package:factory_dashboard/automation/monitoring.dart';

void main() {
  test('Only new benchmark alerts reach the bell', () {
    final before = {'runs': [], 'tasks': []};
    final next = {
      ...before,
      'monitorAlerts': [
        {
          'id': 'one',
          'key': 'project',
          'mode': 'test',
          'warning': 'Quota under target',
          'passed': 2,
          'count': 3,
          'seconds': 2.4,
        },
      ],
    };
    final feed = ActivityFeed();
    feed.compare(before, next);
    feed.compare(next, next);
    expect(feed.items.single.title, 'Benchmark · Quota under target');
    expect(feed.items.single.detail, contains('2/3'));
    expect(feed.items.single.monitor, isTrue);
  });
  for (final width in [375.0, 1180.0]) {
    testDashboard('Configure benchmark, inspect trends, disable at $width', (
      t,
    ) async {
      await t.resize(width, 820);
      Map? plan;
      final calls = <Map>[];
      final stamp = DateTime.now().toUtc();
      final sample = {
        'head': 'a' * 40,
        'branch': 'main',
        'passed': 2,
        'seconds': 2.5,
        'warning': 'Quota under target',
        'count': 3,
        'minimum': 90,
        'maximum': 0,
        'mode': 'test',
      };
      await t.show(
        TestApp(
          home: ScrollArea(
            child: MonitoringPanel(
              request: (path, body) async {
                expect(path, 'monitor');
                final data = jsonDecode(body);
                calls.add(data);
                switch (data['action']) {
                  case 'status':
                    return jsonEncode({
                      'tools': true,
                      'rows': [
                        {
                          'key': 'demo',
                          'repository': 'example/demo',
                          'directory': '/demo',
                          'passed': 0,
                          'failed': 0,
                          'cancelled': 0,
                          'seconds': 0,
                          'benchmark': plan,
                        },
                      ],
                    });
                  case 'preview':
                    return '{"branch":"main","directory":"/demo"}';
                  case 'benchEnable':
                    plan = {
                      ...data as Map,
                      'due': stamp.millisecondsSinceEpoch ~/ 1000 + 3600,
                    };
                  case 'benchDisable':
                    plan = null;
                }
                return jsonEncode({
                  'plan': plan,
                  'history': [
                    for (final n in [1, 2, 20])
                      {
                        ...sample,
                        'started': stamp
                            .subtract(Duration(days: n))
                            .toIso8601String(),
                      },
                  ],
                });
              },
            ),
          ),
        ),
      );
      await t.pump();
      Future<void> tap(String title) async {
        final f = see.text(title);
        await t.pump();
        await t.tap(f);
        await t.pump();
      }

      await tap('Benchmark-Center');
      expect(see.textContaining('3 Series ·'), findsOneComponent);
      await tap('7 Days');
      expect(see.textContaining('2 Series ·'), findsOneComponent);
      await tap('Hourly');
      await t.enterText(see.byType(TextField).last, '15');
      await tap('Schedule benchmark');
      await tap('Activation');
      expect(plan?['minutes'], 60);
      expect(plan?['maximum'], 15);
      expect(plan?['branch'], 'main');
      await tap('Disable benchmark');
      expect(plan, isNull);
      expect(calls.where((r) => r['action'] == 'benchEnable').length, 1);
      await t.show(const SizedBox());
    });
  }
}
