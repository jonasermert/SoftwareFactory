import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';
import 'package:factory_dashboard/quality/quality_dashboard.dart';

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
Future<void> tap(Tester t, Finder f) async {
  await t.pump();
  await t.tap(f);
  await t.pump();
}

void main() {
  for (final width in [840.0, 1240.0]) {
    testDashboard('Portfolio at $width ranks, filters and measures coverage', (
      t,
    ) async {
      await t.resize(width, 970);
      final calls = <Map>[];
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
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
      await t.pump();
      await tap(t, see.text('Projects'));
      await tap(t, see.text('Quality'));
      expect(see.text('1 / 2'), findsOneComponent);
      expect(see.text('#1 · demobutton'), findsOneComponent);
      expect(see.textContaining('Without rank'), findsOneComponent);
      await tap(t, see.text('Debt tickets'));
      expect(see.textContaining('Without rank'), findsNothing);
      await tap(t, see.text('#1 · demobutton'));
      expect(see.text('#7 · Separate state'), findsOneComponent);
      expect(see.text('sample_package'), findsOneComponent);
      await tap(t, see.text('Testing and test coverage'));
      await tap(t, see.text('Test coverage'));
      expect(calls.last['mode'], 'coverage');
      expect(calls.last['key'], 'demobutton');
      await t.show(const SizedBox());
    });
  }
  testDashboard('Narrow view supports retry and an expanded 30-day heatmap', (
    t,
  ) async {
    await t.resize(340, 800);
    int n = 0;
    await t.show(
      TestApp(
        home: ScrollArea(
          child: QualityDashboard(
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
    );
    await t.pump();
    await tap(t, see.byTooltip('Reloading quality'));
    await tap(t, see.text('30 Days'));
    await tap(t, see.text('All 12 Projects in the Heatmap'));
    expect(see.text('Only the first 10 Displays'), findsOneComponent);
    expect(see.text('×'), findsNComponents(12));
  });
}
