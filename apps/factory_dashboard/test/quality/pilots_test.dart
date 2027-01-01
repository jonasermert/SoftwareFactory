import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/quality/pilots.dart';

import 'pilot_fixture.dart';

void main() {
  final calls = <dynamic>[];
  Future<void> start(Tester t, String role, {bool conflict = false}) async {
    calls.clear();
    await t.resize(role == 'viewer' ? 320 : 940, 1200);
    await t.show(
      TestApp(
        home: ScrollArea(
          child: PilotPanel(
            role: role,
            request: (path, body) async {
              expect(path, 'pilots');
              calls.add(jsonDecode(body));
              return conflict && calls.length > 1 ? 'conflict' : pilotSnapshot;
            },
          ),
        ),
      ),
    );
    await t.pump();
  }

  testDashboard('Viewer sees both projects without actions on a phone', (
    t,
  ) async {
    await start(t, 'viewer');
    expect(see.text('Decision-making'), findsNothing);
    expect(see.text('Waiting for predecessors'), findsOneComponent);
    expect(see.text('PR #4 ↗'), findsOneComponent);
  });
  testDashboard(
    'Only the first specification is actionable and reason is required',
    (t) async {
      await start(t, 'operator');
      expect(see.text('Decision-making'), findsOneComponent);
      await t.tap(see.text('Decision-making'));
      await t.pump();
      expect(
        t
            .component<FilledButton>(
              see.withText(FilledButton, 'Save decision'),
            )
            .onPressed,
        isNull,
      );
      await t.enterText(see.byType(TextField), 'Please add');
      await t.pump();
      await t.tap(see.text('Save decision'));
      await t.pump();
      expect(calls.last, {
        'action': 'spec',
        'revision': 'test-only',
        'verdict': 'revise',
        'project': 'demobutton',
        'reason': 'Please add',
      });
    },
  );
  testDashboard('No replay after a conflicting decision', (t) async {
    await start(t, 'admin', conflict: true);
    await t.tap(see.text('Decision-making'));
    await t.pump();
    await t.enterText(see.byType(TextField), 'Further tests');
    await t.pump();
    await t.tap(see.text('Save decision'));
    await t.pump();
    expect(calls.length, 2);
    expect(see.textContaining('The status has changed'), findsOneComponent);
  });
}
