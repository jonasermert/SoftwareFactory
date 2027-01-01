import 'dart:async';
import 'dart:convert';

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/board/tasks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/preview_test.dart' show fixture;

void main() {
  testWidgets('viewer keeps invalid local filters until they can be saved', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 1050));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final views = <Map<String, dynamic>>[];
    final writes = <Map>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TaskPanel(
              rows: const [],
              projects: const [
                {'key': 'demo'},
              ],
              agents: const [],
              project: null,
              busy: false,
              readOnly: true,
              views: views,
              refreshViews: (data) async {
                writes.add(data);
                views.add({
                  'id': 8,
                  'revision': 1,
                  'startup': false,
                  'name': data['name'],
                  'filters': data['filters'],
                });
                return views;
              },
              save: (_) async => fail('viewer cannot edit cards'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Managing views'));
    await t.pumpAndSettle();
    final name = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'View name',
    );
    final search = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Search cards',
    );
    final validName = 'e\u0301' * 30;
    final validSearch = '🧪' * 200;
    Future<void> save(String title, String query) async {
      await t.enterText(name, title);
      await t.enterText(search, query);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Newly save'));
      await t.tap(find.text('Newly save'));
      await t.pumpAndSettle();
    }

    for (final (title, query, error) in [
      (
        '$validName!',
        '',
        'Use up to 60 printable characters for the view name.',
      ),
      (
        'My\u200Bview',
        '',
        'Use up to 60 printable characters for the view name.',
      ),
      (
        validName,
        '$validSearch!',
        'Use up to 200 printable characters for a saved search.',
      ),
      (
        validName,
        'one\u2028two',
        'Use up to 200 printable characters for a saved search.',
      ),
    ]) {
      await save(title, query);
      expect(writes, isEmpty);
      expect(find.text(error), findsOneWidget);
      expect(t.widget<TextField>(name).controller!.text, title);
      expect(t.widget<TextField>(search).controller!.text, query);
    }
    await save(' $validName ', validSearch);
    expect(writes.single['action'], 'saveView');
    expect(writes.single['name'], validName);
    expect(writes.single['filters']['search'], validSearch);
    expect(find.textContaining('printable characters'), findsNothing);
    expect(t.takeException(), isNull);
  });
  for (final change in [
    'restored',
    'edited',
    'renamed',
    'startup',
    'removed',
  ]) {
    testWidgets('personal view refresh after $change', (t) async {
      final original = <String, dynamic>{
        'id': 8,
        'revision': 1,
        'name': 'Mine',
        'startup': true,
        'reason': change == 'restored' ? 'project' : null,
        'filters': change == 'restored' ? null : {'search': 'alpha'},
      };
      final updated = {
        ...original,
        'name': change == 'renamed' ? 'New name' : 'Mine',
        'revision': 2,
        'startup': false,
        'reason': null,
        'filters': {'search': change == 'edited' ? 'beta' : 'alpha'},
      };
      final requests = <Map>[];
      Future<void> render(Map<String, dynamic>? row) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TaskPanel(
                  projects: const [
                    {'key': 'demo'},
                  ],
                  agents: const [],
                  project: null,
                  busy: false,
                  views: row == null ? null : [row],
                  rows: [
                    for (final i in [1, 2])
                      {
                        'id': i,
                        'title': i == 1 ? 'Alpha' : 'Beta',
                        'project': 'demo',
                        'state': 'todo',
                        'labels': [],
                      },
                  ],
                  refreshViews: (payload) async {
                    requests.add(payload);
                    return [row!];
                  },
                  save: (_) async => fail('refresh must not change cards'),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      await render(original);
      expect(find.text('Beta'), findsNothing);
      expect(
        find.text('Alpha'),
        change == 'restored' ? findsNothing : findsOneWidget,
      );
      await render(change == 'removed' ? null : updated);
      expect(requests, [
        {'action': 'openView', 'view': 8},
      ]);
      if (change == 'startup') {
        expect(find.text('Alpha'), findsOneWidget);
        expect(find.text('Beta'), findsNothing);
        expect(find.text('Retry'), findsNothing);
        return;
      }
      expect(find.text('Alpha'), findsNothing);
      expect(find.text('Beta'), findsNothing);
      expect(find.text('New task'), findsNothing);
      if (change != 'removed') {
        await t.tap(find.text('Retry'));
        await t.pumpAndSettle();
        expect(requests, List.filled(2, {'action': 'openView', 'view': 8}));
        expect(
          find.text('Alpha'),
          change == 'edited' ? findsNothing : findsOneWidget,
        );
        expect(
          find.text('Beta'),
          change == 'edited' ? findsOneWidget : findsNothing,
        );
      }
      await t.tap(find.text('Reset'));
      await t.pumpAndSettle();
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
    });
  }
  testWidgets(
    'dashboard keeps a failed startup closed across refresh and retry',
    (t) async {
      await t.binding.setSurfaceSize(const Size(1240, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final data = jsonDecode(await fixture('snapshot', ''));
      final view = <String, dynamic>{
        'name': 'Old plan',
        'id': 8,
        'revision': 1,
        'startup': true,
        'filters': {'search': 'old plan'},
      };
      data['views'] = [view];
      var opens = 0;
      await t.pumpWidget(
        FactoryApp(
          transport: (path, body) async {
            if (path == 'tasks') {
              expect(jsonDecode(body), {'action': 'openView', 'view': 8});
              opens++;
              if (opens == 1) throw const FormatException();
              view['filters'] = null;
              view['reason'] = 'closed';
            }
            return jsonEncode(data);
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Open board'));
      await t.pumpAndSettle();
      expect(opens, 1);
      expect(find.text('New task'), findsNothing);
      expect(find.text('Prepare for release'), findsNothing);
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(opens, 2);
      expect(find.textContaining('Milestone completed.'), findsOneWidget);
      expect(find.text('New task'), findsNothing);
      expect(find.text('Prepare for release'), findsNothing);
      await t.tap(find.text('Reset'));
      await t.pumpAndSettle();
      expect(find.text('New task'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  for (final failure in ['offline', 'deleted', 'unknown', 'incomplete']) {
    testWidgets('startup view ($failure) stays empty until retry or reset', (
      t,
    ) async {
      final gate = Completer<void>();
      final requests = <Map>[];
      final view = <String, dynamic>{
        'id': 7,
        'name': 'Focused',
        'revision': 1,
        'startup': true,
        'filters': {'search': 'alpha'},
      };
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TaskPanel(
                projects: const [
                  {'key': 'demo'},
                ],
                project: null,
                agents: const [],
                busy: false,
                rows: [
                  for (final i in [1, 2])
                    {
                      'id': i,
                      'project': 'demo',
                      'state': 'todo',
                      'title': i == 1 ? 'Alpha' : 'Beta',
                      'archived': false,
                      'labels': [],
                    },
                ],
                views: [view],
                refreshViews: (data) async {
                  requests.add(data);
                  if (requests.length > 1) return [view];
                  await gate.future;
                  return switch (failure) {
                    'offline' => null,
                    'deleted' => [],
                    'unknown' => [
                      {...view, 'reason': 'unrecognized', 'filters': null},
                    ],
                    _ => [
                      {...view, 'filters': null},
                    ],
                  };
                },
                save: (_) async => fail('opening a view must not change cards'),
              ),
            ),
          ),
        ),
      );
      void hidden() {
        expect(find.text('Beta'), findsNothing);
        expect(find.text('New task'), findsNothing);
      }

      hidden();
      await t.pump();
      hidden();
      gate.complete();
      await t.pumpAndSettle();
      hidden();
      expect(find.textContaining('View not available'), findsOneWidget);
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(requests, List.filled(2, {'action': 'openView', 'view': 7}));
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsNothing);
      await t.tap(find.text('Reset'));
      await t.pumpAndSettle();
      expect(find.text('Beta'), findsOneWidget);
    });
  }
  for (final width in [340.0, 1100.0]) {
    testWidgets(
      'Startup rechecks personal filters and reset clears them at $width',
      (t) async {
        await t.binding.setSurfaceSize(Size(width, 1200));
        addTearDown(() => t.binding.setSurfaceSize(null));
        final view = <String, dynamic>{
          'id': 7,
          'name': 'Private',
          'revision': 1,
          'startup': true,
          'filters': {
            'search': 'alpha',
            'priority': 'high',
            'blocked': false,
            'sort': 'due',
          },
        };
        final calls = <Map>[];
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TaskPanel(
                  rows: [
                    for (final i in [1, 2])
                      {
                        'id': i,
                        'project': 'demo',
                        'state': 'todo',
                        'title': i == 1 ? 'Alpha' : 'Beta',
                        'priority': 'high',
                        'archived': false,
                        'labels': [],
                      },
                  ],
                  projects: const [
                    {'key': 'demo'},
                  ],
                  project: null,
                  agents: const [],
                  busy: false,
                  readOnly: true,
                  views: [view],
                  refreshViews: (data) async {
                    calls.add(data);
                    return [view];
                  },
                  save: (_) async => fail('readonly'),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(calls.single, {'action': 'openView', 'view': 7});
        expect(find.text('Alpha'), findsOneWidget);
        expect(find.text('Beta'), findsNothing);
        await t.tap(find.text('Reset'));
        await t.pumpAndSettle();
        expect(find.text('Beta'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
  for (final reason in ['project', 'closed']) {
    testWidgets('Unavailable $reason never expands to all tasks', (t) async {
      final view = <String, dynamic>{
        'id': 3,
        'name': 'Private',
        'revision': 1,
        'startup': true,
        'reason': reason,
      };
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TaskPanel(
                rows: const [
                  {
                    'id': 1,
                    'project': 'demo',
                    'state': 'todo',
                    'title': 'Other',
                    'archived': false,
                    'labels': [],
                  },
                ],
                projects: const [
                  {'key': 'demo'},
                ],
                project: null,
                agents: const [],
                busy: false,
                views: [view],
                refreshViews: (_) async => [view],
                save: (_) async {},
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Other'), findsNothing);
      expect(
        find.textContaining(
          reason == 'project' ? 'Project removed' : 'Milestone completed',
        ),
        findsOneWidget,
      );
    });
  }
}
