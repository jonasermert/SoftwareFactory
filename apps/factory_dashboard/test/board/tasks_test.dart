import '../support.dart';

import 'package:factory_dashboard/board/tasks.dart';

void main() {
  final writes = <Map<String, dynamic>>[];
  Future<void> start(
    Tester tester, {
    double width = 1000,
    bool viewer = false,
    bool busy = false,
    bool withChecklist = false,
  }) async {
    writes.clear();
    await tester.resize(width, 850);
    await tester.show(
      TestApp(
        home: ScrollArea(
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
    );
    await tester.pump();
  }

  for (final (name, viewer, busy, archive) in [
    ('editor', false, false, false),
    ('viewer', true, false, false),
    ('pending write', false, true, false),
    ('archived', false, false, true),
  ]) {
    testDashboard('board checklist for $name', (t) async {
      await start(
        t,
        width: 390,
        viewer: viewer,
        busy: busy,
        withChecklist: true,
      );
      if (archive) {
        await t.tap(see.text('Archive'));
        await t.pump();
      }
      final id = archive ? 3 : 1;
      final card = see.byLabel('Task #$id');
      final summary = see.descendant(of: card, matching: see.text('1/2 done'));
      await t.tap(summary);
      await t.pump();
      final first = see.withText(CheckboxListTile, 'First step $id');
      final second = see.withText(CheckboxListTile, 'Verified $id');
      expect(t.component<CheckboxListTile>(first).value, isFalse);
      expect(t.component<CheckboxListTile>(second).value, isTrue);
      await t.tap(first);
      await t.pump();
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
  Finder textField(String name) =>
      see.where((w) => w is TextField && w.decoration.labelText == name);
  for (final (label, key, limit) in [
    ('Title', 'title', 140),
    ('Category', 'category', 50),
    ('Description · Markdown', 'description', 6000),
    ('Comments', 'comment', 2000),
    ('Checklist item', 'checklist', 140),
  ]) {
    testDashboard('keep $label editable until it fits the API limit', (
      t,
    ) async {
      await start(t, width: 390);
      final discussion = key == 'comment';
      final checklist = key == 'checklist';
      final trigger = discussion
          ? see.byIcon(Icons.chatBubbleOutline).first
          : see.text('Task 1');
      await t.tap(trigger);
      await t.pump();
      final field = textField(label);
      final confirm = see.withText(
        FilledButton,
        discussion ? 'Commentary' : 'Save',
      );
      final valid = '🧪' * (limit - 2) + combined;
      await t.enterText(field, '$valid!');
      await t.pump();
      expect(t.component<FilledButton>(confirm).onPressed, isNull);
      if (checklist) {
        expect(t.component<IconButton>(see.byTooltip('Add')).onPressed, isNull);
      }
      expect(see.text('Maximum $limit characters'), findsOneComponent);
      expect(writes, isEmpty);
      await t.enterText(field, valid);
      await t.pump();
      expect(see.text('Maximum $limit characters'), findsNothing);
      if (checklist) {
        await t.tap(see.byTooltip('Add'));
        await t.pump();
      }
      await t.tap(confirm);
      await t.pump();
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
  testDashboard('Drag uses original revision and destination state', (
    tester,
  ) async {
    await start(tester);
    await tester.drag(
      see.text('Task 1'),
      see.byKey(const ValueKey('lane-doing')),
    );
    await tester.pump();
    expect(writes.single, {
      'id': 1,
      'revision': 7,
      'patch': {'state': 'doing'},
    });
  });
  testDashboard('Phone search, overdue and archive restore', (tester) async {
    await start(tester, width: 320);
    await tester.enterText(see.byType(TextField), 'DEv');
    await tester.tap(see.text('Overdue'));
    await tester.pump();
    expect(see.text('Task 1'), findsOneComponent);
    expect(see.text('Task 2'), findsNothing);
    await tester.tap(see.text('Archive'));
    await tester.pump();
    expect(see.text('Task 1'), findsNothing);
    await tester.tap(see.byTooltip('Recovery'));
    expect(writes.single, {
      'id': 3,
      'revision': 7,
      'patch': {'archived': false},
    });
  });
  testDashboard('Only fields edited in the dialog are submitted', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(see.text('Task 1'));
    await tester.pump();
    await tester.enterText(
      see.byKey(const ValueKey('task-title')),
      'New title',
    );
    await tester.pump();
    await tester.tap(see.text('Save'));
    await tester.pump();
    expect(writes.single, {
      'id': 1,
      'revision': 7,
      'patch': {'title': 'New title'},
    });
  });

  testDashboard('Checklist exposes separate toggle and removal on mobile', (
    tester,
  ) async {
    await start(tester, width: 390);
    await tester.tap(see.text('Task 1'));
    await tester.pump();
    final entry = see.where(
      (w) => w is TextField && w.decoration.labelText == 'Checklist item',
    );
    for (final name in ['Mobil', 'Later']) {
      await tester.enterText(entry, name);
      await tester.pump();
      await tester.tap(see.byTooltip('Add'));
      await tester.pump();
    }
    await tester.tap(see.text('Mobil'));
    await tester.pump();
    await tester.tap(see.byTooltip('Remove Later'));
    await tester.pump();
    expect(see.text('Later'), findsNothing);
    expect(see.byTooltip('Remove Mobil'), findsOneComponent);
    await tester.tap(see.text('Save'));
    await tester.pump();
    expect(writes.single['patch'], {
      'checklist': [
        {'title': 'Mobil', 'done': true},
      ],
    });
  });

  testDashboard(
    'rename a checked draft while retaining order and cancellation',
    (t) async {
      await start(t, width: 390, withChecklist: true);
      await t.tap(see.text('Task 1'));
      await t.pump();
      final rename = see.byTooltip('Edit Verified 1');
      final dialog = see.withText(AlertDialog, 'Edit checklist item');
      final name = see.descendant(of: dialog, matching: see.byType(TextField));
      final apply = see.withText(FilledButton, 'Apply');
      Future<void> openRename() async {
        await t.tap(rename);
        await t.pump();
      }

      await openRename();
      await t.enterText(name, 'Discarded');
      await t.pump();
      await t.tap(see.descendant(of: dialog, matching: see.text('Cancel')));
      await t.pump();
      expect(see.text('Verified 1'), findsOneComponent);

      await openRename();
      await t.enterText(name, 'e\u0301' * 71);
      await t.pump();
      expect(t.component<FilledButton>(apply).onPressed, isNull);
      expect(see.text('Maximum 140 characters'), findsOneComponent);
      await t.enterText(name, '  Geprüft · 東京  ');
      await t.pump();
      await t.tap(apply);
      await t.pump();
      expect(see.text('Geprüft · 東京'), findsOneComponent);
      expect(writes, isEmpty);

      final entry = textField('Checklist item');
      await t.enterText(entry, 'Last');
      await t.submit();
      await t.pump();
      expect(see.text('Last'), findsOneComponent);
      await t.tap(see.text('Save'));
      await t.pump();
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
    },
  );
}
