import 'dart:async';
import 'dart:convert';

import 'package:factory_windows/dashboard/projects/github.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const date = '2026-12-18T12:15:00Z';
String result(String key) => jsonEncode({
  'repository': 'sample_apps/$key',
  'status': 'ok',
  'branch': 'main',
  'fetchedAt': date,
  'pulls': [
    {
      'number': 8,
      'title': 'Review $key',
      'sha': 'a' * 40,
      'review': 'APPROVED',
      'state': 'OPEN',
      'date': date,
    },
  ],
  'issues': [
    {'number': 7, 'title': 'Error', 'state': 'CLOSED', 'date': date},
  ],
  'commits': [
    {'sha': 'b' * 40, 'title': 'Change', 'date': date},
  ],
});
Future<void> show(WidgetTester t, Future<String> Function(String) load) async {
  await t.binding.setSurfaceSize(const Size(320, 950));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: GithubPanel(
            projects: [
              for (final k in ['one', 'two'])
                {'key': k, 'repository': 'sample_apps/$k'},
            ],
            initial: null,
            request: (path, body) {
              expect(path, 'github');
              return load(jsonDecode(body)['project']);
            },
          ),
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  testWidgets('Mobile Review, Issue Filter and SHA Search', (t) async {
    await show(t, (k) async => result(k));
    expect(find.text('Approved'), findsOneWidget);
    await t.tap(find.text('Issues  1'));
    await t.pumpAndSettle();
    expect(find.text('Closed'), findsOneWidget);
    await t.tap(find.text('Open only'));
    await t.pumpAndSettle();
    expect(find.text('Closed'), findsNothing);
    await t.tap(find.text('Commits  1'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'BBBB');
    await t.pump();
    expect(find.text('Change'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'xxxxx');
    await t.pump();
    expect(find.text('Change'), findsNothing);
  });
  testWidgets('Late response does not overwrite another project', (t) async {
    final pending = Completer<String>();
    await show(t, (k) => k == 'one' ? pending.future : Future.value(result(k)));
    await t.tap(find.text('two'));
    await t.pump();
    pending.complete(result('one'));
    await t.pumpAndSettle();
    expect(find.text('sample_apps/two'), findsOneWidget);
    expect(find.text('sample_apps/one'), findsNothing);
  });
  testWidgets('Connection error marks old data', (t) async {
    var first = true;
    await show(t, (k) async {
      if (!first) throw Exception();
      first = false;
      return result(k);
    });
    await t.tap(find.text('Refresh GitHub'));
    await t.pumpAndSettle();
    expect(find.textContaining('Last known state'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
  });
}
