import 'package:factory_windows/dashboard/board/tasks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final writes = <Map<String, dynamic>>[];
  Future<void> start(
    WidgetTester tester, {
    double width = 1000,
    bool viewer = false,
    bool busy = false,
    bool withChecklist = false,
  }) async {
    writes.clear();
    await tester.binding.setSurfaceSize(Size(width, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TaskPanel(
              rows: [
                for (var i = 1; i <= 3; i++)
                  {
                    'id': i,
                    'project': 'demo',
                    'state': i == 2 ? 'done' : 'todo',
                    'revision': 7,
                    'title': 'Task $i',
                    'due': '2001-01-01',
                    'archived': i == 3,
                    'labels': ['dev'],
                    'priority': 'high',
                    'description': '**Test**',
                    'category': '',
                    'agent': '',
                    'checklist': [
                      if (withChecklist) ...[
                        {'title': 'First step $i', 'done': false},
                        {'title': 'Verified $i', 'done': true},
                      ],
                    ],
                  },
              ],
              projects: const [
                {'key': 'demo'},
              ],
              agents: const [],
              project: null,
              busy: busy,
              readOnly: viewer,
              save: (v) async {
                writes.add(v);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (name, viewer, busy, archive) in [
    ('editor', false, false, false),
    ('viewer', true, false, false),
    ('pending write', false, true, false),
    ('archived', false, false, true),
  ]) {
    testWidgets('board checklist for $name', (t) async {
      await start(
        t,
        width: 390,
        viewer: viewer,
        busy: busy,
        withChecklist: true,
      );
      if (archive) {
        await t.tap(find.text('Archive'));
        await t.pumpAndSettle();
      }
      final id = archive ? 3 : 1;
      final card = find.bySemanticsLabel('Task #$id');
      final summary = find.descendant(
        of: card,
        matching: find.text('1/2 done'),
      );
      await t.ensureVisible(summary);
      await t.tap(summary);
      await t.pumpAndSettle();
      final first = find.widgetWithText(CheckboxListTile, 'First step $id');
      final second = find.widgetWithText(CheckboxListTile, 'Verified $id');
      expect(t.widget<CheckboxListTile>(first).value, isFalse);
      expect(t.widget<CheckboxListTile>(second).value, isTrue);
      await t.ensureVisible(first);
      await t.tap(first);
      await t.pumpAndSettle();
      if (viewer || busy || archive) {
        expect(writes, isEmpty);
      } else {
        expect(writes.single, {
          'id': id,
          'revision': 7,
          'patch': {
            'checklist': [
              {'title': 'First step $id', 'done': true},
              {'title': 'Verified $id', 'done': true},
            ],
          },
        });
      }
    });
  }

  // Combining marks share a grapheme. The API counts both code points.
  const combined = 'e\u0301';
  Finder textField(String name) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == name,
  );
  for (final (label, key, limit) in [
    ('Title', 'title', 140),
    ('Category', 'category', 50),
    ('Description · Markdown', 'description', 6000),
    ('Comments', 'comment', 2000),
    ('Checklist item', 'checklist', 140),
  ]) {
    testWidgets('keep $label editable until it fits the API limit', (t) async {
      await start(t, width: 390);
      final discussion = key == 'comment';
      final checklist = key == 'checklist';
      final trigger = discussion
          ? find.byIcon(Icons.chat_bubble_outline).first
          : find.text('Task 1');
      await t.ensureVisible(trigger);
      await t.tap(trigger);
      await t.pumpAndSettle();
      final field = textField(label);
      final confirm = find.widgetWithText(
        FilledButton,
        discussion ? 'Commentary' : 'Save',
      );
      final valid = '🧪' * (limit - 2) + combined;
      await t.ensureVisible(field);
      await t.enterText(field, '$valid!');
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(confirm).onPressed, isNull);
      if (checklist) {
        expect(
          t
              .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add))
              .onPressed,
          isNull,
        );
      }
      expect(find.text('Maximum $limit characters'), findsOneWidget);
      expect(writes, isEmpty);
      await t.enterText(field, valid);
      await t.pumpAndSettle();
      expect(find.text('Maximum $limit characters'), findsNothing);
      if (checklist) {
        await t.ensureVisible(find.byTooltip('Add'));
        await t.tap(find.byTooltip('Add'));
        await t.pumpAndSettle();
      }
      await t.tap(confirm);
      await t.pumpAndSettle();
      expect(writes.single, {
        'id': 1,
        'revision': 7,
        if (discussion)
          'comment': valid
        else
          'patch': {
            key: checklist
                ? [
                    {'title': valid, 'done': false},
                  ]
                : valid,
          },
      });
    });
  }
  testWidgets('Drag uses original revision and destination state', (
    tester,
  ) async {
    await start(tester);
    final from = tester.getCenter(find.text('Task 1'));
    final to = tester.getCenter(find.byKey(const ValueKey('lane-doing')));
    await tester.dragFrom(from, to - from);
    await tester.pumpAndSettle();
    expect(writes.single, {
      'id': 1,
      'revision': 7,
      'patch': {'state': 'doing'},
    });
  });
  testWidgets('Phone search, overdue and archive restore', (tester) async {
    await start(tester, width: 320);
    await tester.enterText(find.byType(TextField), 'DEv');
    await tester.tap(find.text('Overdue'));
    await tester.pumpAndSettle();
    expect(find.text('Task 1'), findsOneWidget);
    expect(find.text('Task 2'), findsNothing);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.text('Task 1'), findsNothing);
    await tester.tap(find.byTooltip('Recovery'));
    expect(writes.single, {
      'id': 3,
      'revision': 7,
      'patch': {'archived': false},
    });
  });
  testWidgets('Only fields edited in the dialog are submitted', (tester) async {
    await start(tester);
    await tester.tap(find.text('Task 1'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-title')),
      'New title',
    );
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(writes.single, {
      'id': 1,
      'revision': 7,
      'patch': {'title': 'New title'},
    });
  });

  testWidgets('Checklist exposes separate toggle and removal on mobile', (
    tester,
  ) async {
    await start(tester, width: 390);
    await tester.ensureVisible(find.text('Task 1'));
    await tester.tap(find.text('Task 1'));
    await tester.pumpAndSettle();
    final entry = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Checklist item',
    );
    for (final name in ['Mobil', 'Later']) {
      await tester.ensureVisible(entry);
      await tester.enterText(entry, name);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Mobil'));
    await tester.tap(find.text('Mobil'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Remove Later'));
    await tester.tap(find.byTooltip('Remove Later'));
    await tester.pumpAndSettle();
    expect(find.text('Later'), findsNothing);
    expect(find.byTooltip('Remove Mobil'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(writes.single['patch'], {
      'checklist': [
        {'title': 'Mobil', 'done': true},
      ],
    });
  });

  testWidgets('rename a checked draft while retaining order and cancellation', (
    t,
  ) async {
    await start(t, width: 390, withChecklist: true);
    await t.ensureVisible(find.text('Task 1'));
    await t.tap(find.text('Task 1'));
    await t.pumpAndSettle();
    final rename = find.byTooltip('Edit Verified 1');
    final dialog = find.widgetWithText(AlertDialog, 'Edit checklist item');
    final name = find.descendant(
      of: dialog,
      matching: find.byType(TextFormField),
    );
    final apply = find.widgetWithText(FilledButton, 'Apply');
    Future<void> openRename() async {
      await t.ensureVisible(rename);
      await t.tap(rename);
      await t.pumpAndSettle();
    }

    await openRename();
    await t.enterText(name, 'Discarded');
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: dialog, matching: find.text('Cancel')));
    await t.pumpAndSettle();
    expect(find.text('Verified 1'), findsOneWidget);

    await openRename();
    await t.enterText(name, 'e\u0301' * 71);
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(apply).onPressed, isNull);
    expect(find.text('Maximum 140 characters'), findsOneWidget);
    await t.enterText(name, '  Geprüft · 東京  ');
    await t.pumpAndSettle();
    await t.tap(apply);
    await t.pumpAndSettle();
    expect(find.text('Geprüft · 東京'), findsOneWidget);
    expect(writes, isEmpty);

    final entry = textField('Checklist item');
    await t.ensureVisible(entry);
    await t.enterText(entry, 'Last');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(find.text('Last'), findsOneWidget);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(writes.single, {
      'id': 1,
      'revision': 7,
      'patch': {
        'checklist': [
          {'title': 'First step 1', 'done': false},
          {'title': 'Geprüft · 東京', 'done': true},
          {'title': 'Last', 'done': false},
        ],
      },
    });
  });
}
