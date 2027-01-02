import 'dart:ui' show SemanticsRole;

import 'package:factory_windows/dashboard/board/tasks.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final writes = <Map>[];
  Future<void> start(WidgetTester t, {bool viewer = false}) async {
    writes.clear();
    await t.binding.setSurfaceSize(const Size(740, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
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
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> click(WidgetTester t, String label) async {
    await t.tap(find.text(label).last);
    await t.pumpAndSettle();
  }

  testWidgets('Cancel and transfer only after closing preview', (t) async {
    await start(t);
    expect(find.text('No active cards'), findsOneWidget);
    await click(t, 'Sprint 1 · demo');
    await click(t, 'Check completion');
    expect(find.text('#3 Check · Blocked'), findsOneWidget);
    await click(t, 'Cancel');
    expect(writes, isEmpty);
    await click(t, 'Check completion');
    await click(t, 'Back to the backlog');
    await click(t, 'Sprint 2 · 2028-02-01 #2');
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
  testWidgets('a sprint goal must fit the API after trimming', (t) async {
    await start(t);
    await click(t, 'New milestone');
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    final goal = 'e\u0301' * 70;
    await t.enterText(fields.at(0), '$goal!');
    await t.enterText(fields.at(1), '2028-02-29');
    await t.enterText(fields.at(2), '2028-03-01');
    await t.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save planning');
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    expect(find.text('Maximum 140 characters'), findsOneWidget);
    expect(writes, isEmpty);
    await t.enterText(fields.at(0), ' $goal ');
    await t.pumpAndSettle();
    await click(t, 'Save planning');
    expect(writes.single['goal'], goal);
  });
  testWidgets('Invalid dates prevent saving an empty sprint', (t) async {
    await start(t);
    await click(t, 'New milestone');
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    await t.enterText(fields.at(0), 'Test');
    await t.enterText(fields.at(1), '2028-02-29');
    await t.enterText(fields.at(2), '2028-02-28');
    await t.pumpAndSettle();
    final warning = find.text('Check period');
    expect(
      t.getSemantics(warning),
      matchesSemantics(
        label: 'Check period',
        role: kIsWeb ? SemanticsRole.alert : SemanticsRole.none,
        isLiveRegion: !kIsWeb,
      ),
    );
    expect(writes, isEmpty);
    await t.enterText(fields.at(2), '2028-02-29');
    await t.pumpAndSettle();
    expect(warning, findsNothing);
    await click(t, 'Save planning');
    expect(writes.single['cards'], isEmpty);
    expect(writes.single['goal'], 'Test');
  });
  testWidgets('Viewer sees progress and cannot change goals', (t) async {
    await start(t, viewer: true);
    await click(t, 'Sprint 1 · demo');
    expect(find.text('1 blocked'), findsOneWidget);
    for (final label in ['Edit', 'New milestone', 'Check completion']) {
      expect(find.text(label), findsNothing);
    }
  });
}
