import '../support.dart';

import 'dart:async';
import 'dart:convert';

import 'package:factory_dashboard/automation/activity.dart';
import 'package:factory_dashboard/dashboard.dart';

Json snapshot(int count) => {
  'projects': [
    {'key': 'demo'},
  ],
  'agents': [],
  'tasks': [],
  'runs': [
    for (int i = count; i > 0; i--)
      {
        'runId': 'r$i',
        'project': 'demo',
        'status': i.isOdd ? 'failed' : 'passed',
        'recordedAt': '2026-12-18',
        'head': 'abc',
        'steps': [],
      },
  ],
};

void main() {
  test('Initial load is quiet. Stable IDs distinguish identical times and limit history.', () {
    final feed = ActivityFeed();
    feed.compare(null, snapshot(1));
    expect(feed.unread, 0);
    feed.compare(snapshot(1), snapshot(3));
    expect(feed.unread, 2);
    feed.read(feed.items.first);
    expect(feed.unread, 1);
    feed.compare(snapshot(3), snapshot(3));
    expect(feed.items.length, 2);
    feed.compare(snapshot(3), snapshot(80));
    expect(feed.items.length, 50);
    feed.read();
    expect(feed.unread, 0);
  });
  test('Task changes produce a single transition', () {
    final feed = ActivityFeed();
    Json board(String state) => {
      ...snapshot(0),
      'tasks': [
        {'id': 7, 'state': state, 'title': 'Review', 'project': 'demo'},
      ],
    };
    feed.compare(board('todo'), board('doing'));
    expect(feed.items.single.detail, 'Open → In work');
    feed.compare(board('doing'), board('doing'));
    expect(feed.unread, 1);
  });
  testDashboard('Timed refresh, problem filter, read and pause', (
    tester,
  ) async {
    int calls = 0;
    await tester.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (_, _) async => jsonEncode(snapshot(++calls == 1 ? 0 : 2)),
      ),
    );
    await tester.pump();
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(calls, 2);
    await tester.tap(see.byTooltip('Communications 2'));
    await tester.pump();
    expect(see.text('Check run · Passed'), findsOneComponent);
    await tester.tap(see.text('Only problems'));
    await tester.pump();
    expect(see.text('Check run · Passed'), findsNothing);
    expect(see.text('Check run · Error'), findsOneComponent);
    await tester.tap(see.text('All as read'));
    await tester.tap(see.text('Pause'));
    await tester.pump();
    await tester.tap(see.text('Check run · Error'));
    await tester.pump();
    expect(see.byType(TextField), findsOneComponent);
    await tester.pump(const Duration(minutes: 2));
    expect(calls, 2);
    expect(see.text('Paused'), findsOneComponent);
  });
  testDashboard('Temporary failure keeps last snapshot and backs off', (
    tester,
  ) async {
    int calls = 0;
    await tester.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (_, _) async {
          calls++;
          if (calls == 2) throw Exception();
          return calls == 1 ? jsonEncode(snapshot(1)) : '';
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(see.text('Offline'), findsOneComponent);
    expect(see.text('Open board'), findsOneComponent);
    await tester.pump(const Duration(seconds: 16));
    expect(calls, 2);
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(see.text('Offline'), findsNothing);
    expect(calls, 3);
  });
  testDashboard('Requests do not overlap and dispose cancels refresh', (
    tester,
  ) async {
    final delayed = Completer<String>();
    int calls = 0;
    await tester.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (_, _) => ++calls == 1
            ? Future.value(jsonEncode(snapshot(0)))
            : delayed.future,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 2);
    await tester.show(const SizedBox());
    delayed.complete('');
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 2);
  });
  testDashboard('A write conflict refreshes without retrying the mutation', (
    tester,
  ) async {
    final paths = <String>[];
    await tester.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (path, _) async {
          paths.add(path);
          return path == 'tasks' ? 'conflict' : jsonEncode(snapshot(0));
        },
      ),
    );
    await tester.pump();
    await tester.tap(see.text('Open board'));
    await tester.pump();
    await tester.tap(see.text('New task'));
    await tester.pump();
    await tester.enterText(see.byKey(const ValueKey('task-title')), 'Review');
    await tester.pump();
    await tester.tap(see.text('Save'));
    await tester.pump();
    expect(paths, ['snapshot', 'tasks', 'snapshot']);
    const message =
        'This card has since been changed. The current status has been loaded.';
    expect(tester.rolesAround(see.text(message)), contains('alert'));
  });

  testDashboard('Search survives a background update', (tester) async {
    int calls = 0;
    await tester.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (_, _) async => jsonEncode(snapshot(++calls)),
      ),
    );
    await tester.pump();
    await tester.tap(see.text('All runs'));
    await tester.pump();
    await tester.enterText(see.byType(TextField), 'abc');
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(
      tester.component<TextField>(see.byType(TextField)).controller!.text,
      'abc',
    );
    expect(see.text('demo'), findsComponents);
  });
}
