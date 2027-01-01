import '../support.dart';

import 'checks_test.dart' show sample, older, start, folder;

void main() {
  testDashboard('a missing SDK blocks reruns but keeps findings actionable', (
    t,
  ) async {
    await t.resize(390, 844);
    var missing = true;
    final calls = <String>[];
    await start(t, (payload) async {
      calls.add(payload['action']);
      return {
        'startIssue': missing ? 'sdk' : null,
        'history': [
          {...sample, 'status': 'failed', 'code': 1},
        ],
        'output': 'Previous failure',
        'diagnosis': {
          'id': sample['id'],
          'findings': [
            {
              'title': 'Selection lost',
              'category': 'Test failure',
              'hint': 'Check the selection',
              'locations': [],
              'target': {
                'file': 'test/meal_plan_test.dart',
                'name': 'Selection lost',
              },
            },
          ],
        },
      };
    });
    final retry = see.withText(FilledButton, 'Just start this test');
    final task = see.withText(OutlinedButton, 'Create task');
    expect(t.component<FilledButton>(retry).onPressed, isNull);
    expect(t.component<OutlinedButton>(task).onPressed, isNotNull);
    expect(see.text('Previous failure'), findsOneComponent);
    missing = false;
    await t.tap(see.text('Refresh'));
    await t.pump();
    expect(t.component<FilledButton>(retry).onPressed, isNotNull);
    expect(calls, ['status', 'status']);
  });

  testDashboard(
    'diagnosis binds source, board confirmation and retry to the selected run',
    (t) async {
      await t.resize(1000, 1090);
      final calls = <Map>[];
      await start(t, (payload) async {
        calls.add(payload);
        if (payload['action'] == 'source') return {'ok': true};
        if (payload['action'] == 'task') return {'task': 42};
        if (payload['action'] == 'rerun')
          return {
            'history': [sample],
          };
        return {
          'history': [
            {...sample, 'status': 'failed', 'code': 1},
            {...older, 'mode': 'test', 'started': '2026-12-18T12:30:00Z'},
          ],
          'output': '00:02 +8 -1: Weekly plan retains selection after restart [E]\n  Expected: <3>\n    Actual: <2>\n  test/meal_plan_test.dart 42:9    main.<fn>',
          'diagnosis': {
            'id': 'demo',
            'baseline': {...older, 'mode': 'test', 'delta': 1.5},
            'findings': [
              {
                'title': 'Weekly plan retains selection after restart',
                'category': 'Expectations injured',
                'hint': 'Compare Shall and Is. Check the test data first, and then the calculation in the application code.',
                'locations': [
                  {'file': 'test/meal_plan_test.dart', 'line': 42, 'column': 9},
                ],
                'target': {
                  'name': 'Weekly plan retains selection after restart',
                  'file': 'test/meal_plan_test.dart',
                },
              },
            ],
          },
        };
      });
      expect(see.textContaining('Difference +1.5'), findsOneComponent);
      await t.tap(see.text('Cursor'));
      await t.pump();
      expect(calls.last, {
        'key': 'demomeals',
        'action': 'source',
        'index': 0,
        'point': 0,
        'selected': 'demo',
        'editor': 'Cursor.exe',
        'directory': folder,
      });
      await t.tap(see.text('Create task'));
      await t.pump();
      expect(calls.last['action'], 'source');
      await t.tap(see.text('Create'));
      await t.pump();
      expect(see.textContaining('#42'), findsOneComponent);
      await t.tap(see.text('Just start this test'));
      await t.pump();
      expect(calls.last, {
        'key': 'demomeals',
        'action': 'rerun',
        'index': 0,
        'selected': 'demo',
        'directory': folder,
      });
      expect(see.text('Passed'), findsOneComponent);
    },
  );
}
