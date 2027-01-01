import 'package:factory_windows/dashboard/board/tasks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final writes = <Map>[];
  Future<void> start(WidgetTester t, {bool viewer = false}) async {
    writes.clear();
    await t.binding.setSurfaceSize(const Size(1100, 950));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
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
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('card labels stay with the visible task across filtering', (
    t,
  ) async {
    await start(t);
    for (final id in [1, 2, 3]) {
      expect(find.bySemanticsLabel('Task #$id'), findsOneWidget);
    }
    await t.tap(find.text('Blocked'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Task #1'), findsNothing);
    expect(find.bySemanticsLabel('Task #2'), findsOneWidget);
    expect(find.bySemanticsLabel('Task #3'), findsNothing);
    expect(writes, isEmpty);
  });
  testWidgets(
    'Blocked card cannot be dragged to doing and dependencies can be cleared',
    (t) async {
      await start(t);
      expect(find.text('Blocked · Wait for #1 Task 1'), findsOneWidget);
      final from = t.getCenter(find.text('Task 2'));
      await t.dragFrom(
        from,
        t.getCenter(find.byKey(const ValueKey('lane-doing'))) - from,
      );
      await t.pumpAndSettle();
      expect(writes, isEmpty);
      await t.tap(find.text('Task 2'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Remove prerequisite #1'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(writes.single, {
        'id': 2,
        'revision': 7,
        'patch': {'dependsOn': []},
      });
    },
  );
  testWidgets('Successors and foreign projects are excluded', (t) async {
    await start(t);
    await t.tap(find.text('Task 1'));
    await t.pumpAndSettle();
    expect(find.text('No other card available'), findsOneWidget);
  });
  testWidgets(
    'Viewer sees only blocked cards after filtering and cannot edit',
    (t) async {
      await start(t, viewer: true);
      await t.tap(find.text('Blocked'));
      await t.pumpAndSettle();
      expect(find.text('Task 1'), findsNothing);
      expect(find.text('Task 2'), findsOneWidget);
      await t.tap(find.text('Task 2'));
      await t.pumpAndSettle();
      expect(find.text('Save'), findsNothing);
      expect(find.textContaining('Wait for #1 Task 1'), findsWidgets);
    },
  );
}
