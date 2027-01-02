import 'package:factory_windows/dashboard/quality/history.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Report run(String project, String head, int percent) => {
  'project': project,
  'head': head,
  'status': percent >= 80 ? 'passed' : 'failed',
  'recordedAt': '2026-12-18 10:00:00 UTC',
  'seconds': 4.4,
  'coverage': {
    'percent': percent,
    'total': 100,
    'covered': percent,
    'minimum': 80,
  },
  if (percent < 80) 'diagnosis': 'coverage',
  'steps': [
    {'name': 'flutter test', 'status': 'passed', 'exitCode': 0, 'seconds': 3.2},
  ],
};

Future<void> show(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: RunHistory(
            rows: [
              run('alpha', 'a123', 75),
              run('beta', 'b123', 95),
              run('alpha', 'c123', 82),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'percentage-only runs retain their delta without invented line counts',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RunHistory(
                rows: [
                  for (final percent in [75, 60])
                    {
                      'project': 'softwarefactory',
                      'status': 'passed',
                      'coverage': {'percent': percent},
                      'steps': [],
                      'head': 'abcdef',
                    },
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Coverage 75.0 %'), findsOneWidget);
      expect(find.textContaining('+15.0 percentage points'), findsOneWidget);
      expect(find.textContaining('null'), findsNothing);
      expect(find.textContaining('Minimum value'), findsNothing);
    },
  );
  testWidgets(
    'comparison uses the previous run of the same project even when filtered',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Error'));
      await tester.pumpAndSettle();
      expect(find.text('beta'), findsNothing);
      expect(
        find.textContaining(
          '-7.0 percentage points since the previous run (c123)',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('missing test cases'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('1 OF 3 RUNS')),
        matchesSemantics(label: '1 OF 3 RUNS', isLiveRegion: true),
      );
      semantics.dispose();
    },
  );
  testWidgets('commit search and reset work on narrow screens', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await show(tester);
    await tester.enterText(find.byType(TextField), 'B123');
    await tester.pumpAndSettle();
    expect(find.text('beta'), findsOneWidget);
    expect(find.text('alpha'), findsNothing);
    await tester.enterText(find.byType(TextField), 'unknown');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset search filters'));
    await tester.pumpAndSettle();
    expect(find.text('alpha'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
  testWidgets('process exit code remains visible on failed coverage', (
    tester,
  ) async {
    await show(tester);
    await tester.ensureVisible(find.text('Test steps').first);
    await tester.tap(find.text('Test steps').first);
    await tester.pumpAndSettle();
    expect(find.text('Exit 0'), findsOneWidget);
    expect(find.text('3.2 s'), findsOneWidget);
  });
}
