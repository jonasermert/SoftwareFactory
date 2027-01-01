import '../support.dart';

import 'package:factory_dashboard/board/tasks.dart';

void main() {
  final writes = <Map>[];
  Future<void> start(Tester t, {bool viewer = false}) async {
    writes.clear();
    await t.resize(1100, 950);
    await t.show(
      TestApp(
        home: ScrollArea(
          child: TaskPanel(
            rows: [
              for (var id = 1; id <= 3; id++)
                {
                  'id': id,
                  'project': id == 3 ? 'other' : 'demo',
                  'state': 'todo',
                  'revision': 7,
                  'title': 'Task $id',
                  'due': '',
                  'archived': false,
                  'labels': [],
                  'priority': 'normal',
                  'description': '',
                  'category': '',
                  'agent': '',
                  'checklist': [],
                  'dependsOn': <int>[if (id == 2) 1],
                  'blockers': <int>[if (id == 2) 1],
                  'blocked': id == 2,
                  'successors': <int>[if (id == 1) 2],
                  'archiveLocked': id == 1,
                },
            ],
            projects: const [
              {'key': 'demo'},
              {'key': 'other'},
            ],
            agents: const [],
            project: null,
            busy: false,
            readOnly: viewer,
            save: (v) async {
              writes.add(v);
            },
          ),
        ),
      ),
    );
    await t.pump();
  }

  testDashboard('card labels stay with the visible task across filtering', (
    t,
  ) async {
    await start(t);
    for (final id in [1, 2, 3]) {
      expect(see.byLabel('Task #$id'), findsOneComponent);
    }
    await t.tap(see.text('Blocked'));
    await t.pump();
    expect(see.byLabel('Task #1'), findsNothing);
    expect(see.byLabel('Task #2'), findsOneComponent);
    expect(see.byLabel('Task #3'), findsNothing);
    expect(writes, isEmpty);
  });
  testDashboard(
    'Blocked card cannot be dragged to doing and dependencies can be cleared',
    (t) async {
      await start(t);
      expect(see.text('Blocked · Wait for #1 Task 1'), findsOneComponent);
      await t.drag(see.text('Task 2'), see.byKey(const ValueKey('lane-doing')));
      await t.pump();
      expect(writes, isEmpty);
      await t.tap(see.text('Task 2'));
      await t.pump();
      await t.tap(see.byTooltip('Remove prerequisite #1'));
      await t.pump();
      await t.tap(see.text('Save'));
      await t.pump();
      expect(writes.single, {
        'id': 2,
        'revision': 7,
        'patch': {'dependsOn': []},
      });
    },
  );
  testDashboard('Successors and foreign projects are excluded', (t) async {
    await start(t);
    await t.tap(see.text('Task 1'));
    await t.pump();
    expect(see.text('No other card available'), findsOneComponent);
  });
  testDashboard(
    'Viewer sees only blocked cards after filtering and cannot edit',
    (t) async {
      await start(t, viewer: true);
      await t.tap(see.text('Blocked'));
      await t.pump();
      expect(see.text('Task 1'), findsNothing);
      expect(see.text('Task 2'), findsOneComponent);
      await t.tap(see.text('Task 2'));
      await t.pump();
      expect(see.text('Save'), findsNothing);
      expect(see.textContaining('Wait for #1 Task 1'), findsComponents);
    },
  );
}
