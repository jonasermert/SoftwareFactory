import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';
import 'package:factory_dashboard/automation/service_status.dart';
import 'package:factory_dashboard/appearance/design.dart';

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
Future<void> tap(Tester t, Finder f) async {
  await t.pump();
  await t.tap(f);
  await t.pump();
}

void main() {
  for (final width in [840.0, 1240.0]) {
    testDashboard('Dependency comparison and explicit approval at $width', (
      t,
    ) async {
      await t.resize(width, 920);
      final actions = <String>[];
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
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
      await t.pump();
      await tap(t, see.text('Projects'));
      await tap(t, see.text('Packages'));
      await tap(t, see.text('Version differences'));
      expect(see.text('Checking for updates'), findsNComponents(2));
      await tap(t, see.text('Checking for updates').first);
      await tap(t, see.text('Starting test'));
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(see.text('http · 1.4.0 → 1.6.0'), findsOneComponent);
      expect(actions.contains('applyPackage'), isFalse);
      await tap(t, see.text('Take over the lock file'));
      expect(actions.last, 'applyPackage');
      await tap(t, see.text('Close'));
      expect(actions.last, 'packages');
      await t.show(const SizedBox());
    });
  }
  testDashboard('Status link works before login and refreshes on a phone', (
    t,
  ) async {
    await t.resize(360, 780);
    int n = 0;
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (path, body) async {
          if (path == 'snapshot') return '{"error":"login"}';
          expect(path, 'status');
          n++;
          if (n > 1) throw const FormatException();
          return status();
        },
      ),
    );
    await t.pump();
    await tap(t, see.text('System status'));
    expect(see.text('All tested systems work'), findsOneComponent);
    expect(see.text('99.81 %'), findsOneComponent);
    final banner = see
        .ancestor(
          of: see.text("All tested systems work"),
          matching: see.byType(Container),
        )
        .first;
    expect((t.component<Container>(banner).decoration)?.color, green);
    expect(
      t.component<Text>(see.text("All tested systems work")).style?.color,
      panel,
    );
    await t.pump(const Duration(seconds: 61));
    await t.pump();
    expect(see.text('Status not achievable'), findsOneComponent);
    await tap(t, see.byTooltip('To the Factory'));
    expect(see.text('Sign in'), findsOneComponent);
    await t.show(const SizedBox());
  });
  testDashboard('Dashboard footer links to a standalone status page', (
    t,
  ) async {
    await t.resize(1300, 1400);
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (path, body) async =>
            path == 'status' ? status() : await fixture(path, body),
      ),
    );
    await t.pump();

    await tap(t, see.text('System status'));
    expect(see.byType(ServiceStatusPage), findsOneComponent);

    expect(see.text('Task database · Resolved'), findsOneComponent);
    await t.show(const SizedBox());
  });
}
