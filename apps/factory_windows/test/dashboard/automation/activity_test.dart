import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsRole;

import 'package:factory_windows/dashboard/automation/activity.dart';
import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets('Timed refresh, problem filter, read and pause', (tester) async {
    int calls = 0;
    await tester.pumpWidget(
      FactoryApp(
        transport: (_, _) async => jsonEncode(snapshot(++calls == 1 ? 0 : 2)),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(calls, 2);
    await tester.tap(find.byTooltip('Communications'));
    await tester.pumpAndSettle();
    expect(find.text('Check run · Passed'), findsOneWidget);
    await tester.tap(find.text('Only problems'));
    await tester.pumpAndSettle();
    expect(find.text('Check run · Passed'), findsNothing);
    expect(find.text('Check run · Error'), findsOneWidget);
    await tester.tap(find.text('All as read'));
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check run · Error'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
    expect(calls, 2);
    expect(find.text('Paused'), findsOneWidget);
  });
  testWidgets('Temporary failure keeps last snapshot and backs off', (
    tester,
  ) async {
    int calls = 0;
    await tester.pumpWidget(
      FactoryApp(
        transport: (_, _) async {
          calls++;
          if (calls == 2) throw Exception();
          return calls == 1 ? jsonEncode(snapshot(1)) : '';
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Open board'), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
    expect(calls, 2);
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsNothing);
    expect(calls, 3);
  });
  testWidgets('Requests do not overlap and dispose cancels refresh', (
    tester,
  ) async {
    final delayed = Completer<String>();
    int calls = 0;
    await tester.pumpWidget(
      FactoryApp(
        transport: (_, _) => ++calls == 1
            ? Future.value(jsonEncode(snapshot(0)))
            : delayed.future,
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 2);
    await tester.pumpWidget(const SizedBox());
    delayed.complete('');
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });
  testWidgets('A write conflict refreshes without retrying the mutation', (
    tester,
  ) async {
    final paths = <String>[];
    await tester.pumpWidget(
      FactoryApp(
        transport: (path, _) async {
          paths.add(path);
          return path == 'tasks' ? 'conflict' : jsonEncode(snapshot(0));
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open board'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('task-title')), 'Review');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(paths, ['snapshot', 'tasks', 'snapshot']);
    const message =
        'This card has since been changed. The current status has been loaded.';
    expect(
      tester.getSemantics(find.text(message)),
      matchesSemantics(
        label: message,
        role: kIsWeb ? SemanticsRole.alert : SemanticsRole.none,
        isLiveRegion: !kIsWeb,
      ),
    );
  });
  testWidgets('Hidden tab pauses refresh and resumes once', (tester) async {
    int calls = 0;
    await tester.pumpWidget(
      FactoryApp(
        transport: (_, _) async {
          calls++;
          return jsonEncode(snapshot(0));
        },
      ),
    );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(minutes: 3));
    expect(calls, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls, 2);
  });
  testWidgets('Search survives a background update', (tester) async {
    int calls = 0;
    await tester.pumpWidget(
      FactoryApp(transport: (_, _) async => jsonEncode(snapshot(++calls))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('All runs'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'abc',
    );
    expect(find.text('demo'), findsWidgets);
  });
}
