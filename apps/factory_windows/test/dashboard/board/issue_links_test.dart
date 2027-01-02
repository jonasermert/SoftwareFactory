import 'dart:convert';

import 'package:factory_windows/dashboard/projects/github.dart';
import 'package:factory_windows/dashboard/board/tasks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../projects/github_test.dart' show result;

void main() {
  for (final change in ['viewer', 'project', 'revoked', 'repository']) {
    testWidgets('a pending issue preview expires on $change change', (t) async {
      final imports = <Map>[];
      Future<void> render({bool changed = false}) async {
        final next = changed ? change : '';
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: GithubPanel(
                  projects: [
                    if (next != 'revoked')
                      {
                        'key': 'one',
                        'repository': next == 'repository'
                            ? 'sample_apps/moved'
                            : 'sample_apps/one',
                      },
                    {'key': 'two', 'repository': 'sample_apps/two'},
                  ],
                  initial: next == 'project' ? 'two' : 'one',
                  canImport: next != 'viewer',
                  openTask: (_, __) async =>
                      fail('stale preview opened a task'),
                  request: (_, body) async {
                    final args = jsonDecode(body) as Map;
                    if (args['action'] != null) {
                      imports.add(args);
                      return '{"taskId":8}';
                    }
                    final repo = next == 'repository'
                        ? 'moved'
                        : args['project'];
                    final view = jsonDecode(result(repo));
                    view['repositoryId'] = 51;
                    return jsonEncode(view);
                  },
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await render();
      await t.tap(find.text('Issues  1'));
      await t.pumpAndSettle();
      await t.tap(find.text('Taking on a task'));
      await t.pumpAndSettle();
      expect(find.text('sample_apps/one #7 ↗'), findsOneWidget);
      await render(changed: true);
      if (find.text('Create task').evaluate().isNotEmpty) {
        await t.tap(find.text('Create task'));
        await t.pumpAndSettle();
      }
      expect(find.text('sample_apps/one #7 ↗'), findsNothing);
      expect(imports, isEmpty);
      final current = switch (change) {
        'viewer' => 'one',
        'repository' => 'moved',
        _ => 'two',
      };
      expect(find.text('sample_apps/$current'), findsOneWidget);
      if (change == 'viewer')
        expect(find.text('Taking on a task'), findsNothing);
    });
  }

  for (final viewer in [false, true]) {
    testWidgets('Issue preview and linked task, viewer=$viewer', (t) async {
      final requests = <Map>[];
      String? url;
      int? opened;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GithubPanel(
                openLink: (value) => url = value,
                projects: const [
                  {'key': 'one', 'repository': 'sample_apps/one'},
                ],
                initial: 'one',
                canImport: !viewer,
                desktop: true,
                openTask: (key, id) async {
                  expect(key, 'one');
                  opened = id;
                },
                request: (route, body) async {
                  final args = jsonDecode(body);
                  requests.add(args);
                  if (args['action'] == 'importIssue') return '{"taskId":8}';
                  final data = jsonDecode(result('one'));
                  data['repositoryId'] = 51;
                  if (viewer) data['issues'][0]['taskId'] = 8;
                  return jsonEncode(data);
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Issues  1'));
      await t.pumpAndSettle();
      if (viewer) {
        expect(find.text('Taking on a task'), findsNothing);
        await t.tap(find.text('Task #8 Open'));
        await t.pumpAndSettle();
        expect(requests, hasLength(1));
      } else {
        for (final label in ['Cancel', 'Create task']) {
          await t.tap(find.text('Taking on a task'));
          await t.pumpAndSettle();
          await t.tap(find.text('sample_apps/one #7 ↗'));
          expect(url, 'https://github.com/sample_apps/one/issues/7');
          expect(requests, hasLength(1));
          await t.tap(find.text(label));
          await t.pumpAndSettle();
        }
        expect(requests.last, {
          'project': 'one',
          'action': 'importIssue',
          'repositoryId': 51,
          'number': 7,
          'title': 'Error',
          'confirm': true,
        });
      }
      expect(opened, 8);
      if (!viewer) {
        expect(find.text("Taking on a task"), findsNothing);
        opened = null;
        await t.tap(find.text("Task #8 Open"));
        await t.pumpAndSettle();
        expect(
          requests.where((r) => r["action"] == "importIssue"),
          hasLength(1),
        );
        expect(opened, 8);
      }
    });
  }
  testWidgets(
    'Archived linked task opens in read-only mode with stale source',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TaskPanel(
                initialId: 8,
                project: 'one',
                agents: const [],
                busy: false,
                readOnly: true,
                save: (_) async => fail('read only'),
                projects: const [
                  {'key': 'one', 'repository': 'sample_apps/one'},
                ],
                rows: const [
                  {
                    'id': 8,
                    'project': 'one',
                    'title': 'Ticket',
                    'state': 'todo',
                    'archived': true,
                    'labels': [],
                    'issue': {
                      'repository': 'sample_apps/one',
                      'number': 7,
                      'stale': true,
                      'fetchedAt': '2026-01-01T10:00:00Z',
                    },
                  },
                ],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Comments and progress'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('Stale'),
        ),
        findsOneWidget,
      );
      expect(find.text('Commentary'), findsNothing);
    },
  );
}
