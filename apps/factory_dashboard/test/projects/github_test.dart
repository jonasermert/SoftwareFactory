import '../support.dart';

import 'dart:async';
import 'dart:convert';

import 'package:factory_dashboard/projects/github.dart';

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
Future<void> show(Tester t, Future<String> Function(String) load) async {
  await t.resize(320, 950);
  await t.show(
    TestApp(
      home: ScrollArea(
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
  );
  await t.pump();
}

void main() {
  testDashboard('Mobile Review, Issue Filter and SHA Search', (t) async {
    await show(t, (k) async => result(k));
    expect(see.text('Approved'), findsOneComponent);
    await t.tap(see.text('Issues  1'));
    await t.pump();
    expect(see.text('Closed'), findsOneComponent);
    await t.tap(see.text('Open only'));
    await t.pump();
    expect(see.text('Closed'), findsNothing);
    await t.tap(see.text('Commits  1'));
    await t.pump();
    await t.enterText(see.byType(TextField), 'BBBB');
    await t.pump();
    expect(see.text('Change'), findsOneComponent);
    await t.enterText(see.byType(TextField), 'xxxxx');
    await t.pump();
    expect(see.text('Change'), findsNothing);
  });
  testDashboard('Late response does not overwrite another project', (t) async {
    final pending = Completer<String>();
    await show(t, (k) => k == 'one' ? pending.future : Future.value(result(k)));
    await t.tap(see.text('two'));
    await t.pump();
    pending.complete(result('one'));
    await t.pump();
    expect(see.text('sample_apps/two'), findsOneComponent);
    expect(see.text('sample_apps/one'), findsNothing);
  });
  testDashboard('Connection error marks old data', (t) async {
    var first = true;
    await show(t, (k) async {
      if (!first) throw Exception();
      first = false;
      return result(k);
    });
    await t.tap(see.text('Refresh GitHub'));
    await t.pump();
    expect(see.textContaining('Last known state'), findsOneComponent);
    expect(see.text('Approved'), findsOneComponent);
  });
}
