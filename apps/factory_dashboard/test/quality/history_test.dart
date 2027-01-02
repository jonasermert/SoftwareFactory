import '../support.dart';

import 'package:factory_dashboard/quality/history.dart';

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

Future<void> show(Tester tester) async {
  await tester.show(
    TestApp(
      home: ScrollArea(
        child: RunHistory(
          rows: [
            run('alpha', 'a123', 75),
            run('beta', 'b123', 95),
            run('alpha', 'c123', 82),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testDashboard(
    'percentage-only runs retain their delta without invented line counts',
    (tester) async {
      await tester.resize(390, 844);
      await tester.show(
        TestApp(
          home: ScrollArea(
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
      );
      await tester.pump();
      expect(see.text('Coverage 75.0 %'), findsOneComponent);
      expect(see.textContaining('+15.0 percentage points'), findsOneComponent);
      expect(see.textContaining('null'), findsNothing);
      expect(see.textContaining('Minimum value'), findsNothing);
    },
  );
  testDashboard(
    'comparison uses the previous run of the same project even when filtered',
    (tester) async {
      await show(tester);
      await tester.tap(see.withText(ChoiceChip, 'Error'));
      await tester.pump();
      expect(see.text('beta'), findsNothing);
      expect(
        see.textContaining(
          '-7.0 percentage points since the previous run (c123)',
        ),
        findsOneComponent,
      );
      expect(see.textContaining('missing test cases'), findsOneComponent);
      expect(tester.rolesAround(see.text('1 OF 3 RUNS')), contains('status'));
    },
  );
  testDashboard('commit search and reset work on narrow screens', (
    tester,
  ) async {
    await tester.resize(320, 680);
    await show(tester);
    await tester.enterText(see.byType(TextField), 'B123');
    await tester.pump();
    expect(see.text('beta'), findsOneComponent);
    expect(see.text('alpha'), findsNothing);
    await tester.enterText(see.byType(TextField), 'unknown');
    await tester.pump();
    await tester.tap(see.text('Reset search filters'));
    await tester.pump();
    expect(see.text('alpha'), findsNComponents(2));
  });
  testDashboard('process exit code remains visible on failed coverage', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(see.text('Test steps').first);
    await tester.pump();
    expect(see.text('Exit 0'), findsOneComponent);
    expect(see.text('3.2 s'), findsOneComponent);
  });
}
