import 'dart:convert';

import 'package:factory_windows/dashboard/quality/pilots.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pilot_fixture.dart';

void main() {
  final calls = <dynamic>[];
  Future<void> start(
    WidgetTester t,
    String role, {
    bool conflict = false,
  }) async {
    calls.clear();
    await t.binding.setSurfaceSize(Size(role == 'viewer' ? 320 : 940, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PilotPanel(
              role: role,
              request: (path, body) async {
                expect(path, 'pilots');
                calls.add(jsonDecode(body));
                return conflict && calls.length > 1
                    ? 'conflict'
                    : pilotSnapshot;
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Viewer sees both projects without actions on a phone', (
    t,
  ) async {
    await start(t, 'viewer');
    expect(find.text('Decision-making'), findsNothing);
    expect(find.text('Waiting for predecessors'), findsOneWidget);
    expect(find.text('PR #4 ↗'), findsOneWidget);
  });
  testWidgets(
    'Only the first specification is actionable and reason is required',
    (t) async {
      await start(t, 'operator');
      expect(find.text('Decision-making'), findsOneWidget);
      await t.tap(find.text('Decision-making'));
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save decision'),
            )
            .onPressed,
        isNull,
      );
      await t.enterText(find.byType(TextField), 'Please add');
      await t.pump();
      await t.tap(find.text('Save decision'));
      await t.pumpAndSettle();
      expect(calls.last, {
        'action': 'spec',
        'revision': 'test-only',
        'verdict': 'revise',
        'project': 'demobutton',
        'reason': 'Please add',
      });
    },
  );
  testWidgets('No replay after a conflicting decision', (t) async {
    await start(t, 'admin', conflict: true);
    await t.tap(find.text('Decision-making'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Further tests');
    await t.pump();
    await t.tap(find.text('Save decision'));
    await t.pumpAndSettle();
    expect(calls.length, 2);
    expect(find.textContaining('The status has changed'), findsOneWidget);
  });
}
