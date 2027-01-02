import 'dart:convert';

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets('phone shows reports and navigates to workers', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(FactoryApp(transport: fake));
    await tester.pumpAndSettle();
    expect(find.text('Test history'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.text('Your projects\nat a glance.'))
          .headingLevel,
      1,
    );
    await tester.tap(find.byIcon(Icons.hub_outlined));
    await tester.pumpAndSettle();
    expect(find.text('tester'), findsOneWidget);
    final heading = find.ancestor(
      of: find.text('Agents'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.headingLevel == 1,
      ),
    );
    expect(tester.getSemantics(heading).headingLevel, 1);
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });
  testWidgets('wide layout creates a task', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(FactoryApp(transport: fake));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New task'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-title')),
      'Preparing for review',
    );
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Preparing for review'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('failed request offers retry', (tester) async {
    await tester.pumpWidget(
      FactoryApp(transport: (_, _) async => throw Exception()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('not reachable'), findsOneWidget);
    expect(find.byTooltip('Refresh'), findsOneWidget);
  });
}
