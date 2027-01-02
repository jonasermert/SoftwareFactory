import '../support.dart';

import 'package:factory_dashboard/board/tasks.dart';

void main() {
  final writes = <Map>[];
  Future<void> start(Tester t, {bool viewer = false}) async {
    writes.clear();
    await t.resize(740, 1000);
    await t.show(
      TestApp(
        home: ScrollArea(
          child: TaskPanel(
            rows: const [
              {
                'id': 3,
                'title': 'Check',
                'project': 'demo',
                'state': 'todo',
                'revision': 2,
                'milestone': 1,
                'archived': false,
                'labels': [],
                'blocked': true,
              },
            ],
            projects: const [
              {'key': 'demo'},
            ],
            project: 'demo',
            agents: const [],
            busy: false,
            readOnly: viewer,
            milestones: [
              for (final i in [1, 2])
                {
                  'id': i,
                  'project': 'demo',
                  'goal': 'Sprint $i',
                  'start': '2028-0$i-01',
                  'end': '2028-0$i-28',
                  'total': i == 1 ? 1 : 0,
                  'done': 0,
                  'pending': i == 1 ? [3] : [],
                  'overdue': 0,
                  'archived': 0,
                  'blocked': i == 1 ? 1 : 0,
                  'token': 'token-$i',
                  'closed': false,
                },
            ],
            save: (data) async => writes.add(data),
          ),
        ),
      ),
    );
    await t.pump();
  }

  Future<void> click(Tester t, String label) async {
    await t.tap(see.text(label).last);
    await t.pump();
  }

  testDashboard('Cancel and transfer only after closing preview', (t) async {
    await start(t);
    expect(see.text('No active cards'), findsOneComponent);
    await click(t, 'Sprint 1 · demo');
    await click(t, 'Check completion');
    expect(see.text('#3 Check · Blocked'), findsOneComponent);
    await click(t, 'Cancel');
    expect(writes, isEmpty);
    await click(t, 'Check completion');
    await t.choose(see.text('Back to the backlog'), 'Sprint 2 · 2028-02-01 #2');
    await click(t, 'Confirm closeout');
    expect(writes.single, {
      'action': 'closeMilestone',
      'project': 'demo',
      'milestone': 1,
      'token': 'token-1',
      'target': 2,
      'targetToken': 'token-2',
      'confirm': true,
    });
  });
  testDashboard('a sprint goal must fit the API after trimming', (t) async {
    await start(t);
    await click(t, 'New milestone');
    final fields = see.descendant(
      of: see.byType(AlertDialog),
      matching: see.byType(TextField),
    );
    final goal = 'e\u0301' * 70;
    await t.enterText(fields.at(0), '$goal!');
    await t.enterText(fields.at(1), '2028-02-29');
    await t.enterText(fields.at(2), '2028-03-01');
    await t.pump();
    final save = see.withText(FilledButton, 'Save planning');
    expect(t.component<FilledButton>(save).onPressed, isNull);
    expect(see.text('Maximum 140 characters'), findsOneComponent);
    expect(writes, isEmpty);
    await t.enterText(fields.at(0), ' $goal ');
    await t.pump();
    await click(t, 'Save planning');
    expect(writes.single['goal'], goal);
  });
  testDashboard('Invalid dates prevent saving an empty sprint', (t) async {
    await start(t);
    await click(t, 'New milestone');
    final fields = see.descendant(
      of: see.byType(AlertDialog),
      matching: see.byType(TextField),
    );
    await t.enterText(fields.at(0), 'Test');
    await t.enterText(fields.at(1), '2028-02-29');
    await t.enterText(fields.at(2), '2028-02-28');
    await t.pump();
    final warning = see.text('Check period');
    expect(t.rolesAround(warning), contains('alert'));
    expect(writes, isEmpty);
    await t.enterText(fields.at(2), '2028-02-29');
    await t.pump();
    expect(warning, findsNothing);
    await click(t, 'Save planning');
    expect(writes.single['cards'], isEmpty);
    expect(writes.single['goal'], 'Test');
  });
  testDashboard('Viewer sees progress and cannot change goals', (t) async {
    await start(t, viewer: true);
    await click(t, 'Sprint 1 · demo');
    expect(see.text('1 blocked'), findsOneComponent);
    for (final label in ['Edit', 'New milestone', 'Check completion']) {
      expect(see.text(label), findsNothing);
    }
  });
}
