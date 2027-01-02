import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';

void main() {
  Future<String> fake(String path, String body) async => jsonEncode({
    'projects': [
      {'key': 'demo', 'type': 'flutter-app', 'repository': 'demo/app'},
    ],
    'agents': [
      {
        'name': 'tester',
        'description': 'Run tests',
        'role': 'QA',
        'runner': 'linux',
      },
    ],
    'tasks': body.isEmpty
        ? []
        : [
            {...jsonDecode(body), 'state': 'todo', 'id': 1},
          ],
    'runs': [
      {
        'project': 'demo',
        'status': 'passed',
        'head': '1234567',
        'recordedAt': '2026-12-18',
        'steps': [],
      },
    ],
  });
  testDashboard('phone shows reports and navigates to workers', (tester) async {
    await tester.resize(360, 780);
    await tester.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: fake,
      ),
    );
    await tester.pump();
    expect(see.text('Test history'), findsOneComponent);
    expect(
      tester.tagsAround(see.text('Your projects\nat a glance.')),
      contains('h1'),
    );
    await tester.tap(see.byIcon(Icons.hubOutlined));
    await tester.pump();
    expect(see.text('tester'), findsOneComponent);
    expect(tester.tagsAround(see.text('Agents').first), contains('h1'));
  });
  testDashboard('wide layout creates a task', (tester) async {
    await tester.resize(1280, 800);
    await tester.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: fake,
      ),
    );
    await tester.pump();
    await tester.tap(see.text('Tasks'));
    await tester.pump();
    await tester.tap(see.text('New task'));
    await tester.pump();
    await tester.enterText(
      see.byKey(const ValueKey('task-title')),
      'Preparing for review',
    );
    await tester.pump();
    await tester.tap(see.text('Save'));
    await tester.pump();
    expect(see.text('Preparing for review'), findsOneComponent);
  });
  testDashboard('failed request offers retry', (tester) async {
    await tester.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (_, _) async => throw Exception(),
      ),
    );
    await tester.pump();
    expect(see.textContaining('not reachable'), findsOneComponent);
    expect(see.byTooltip('Refresh'), findsOneComponent);
  });
}
