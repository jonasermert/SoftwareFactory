import 'dart:convert';

import 'package:factory_windows/dashboard/automation/anthropic_connection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const secret = 'sk-ant-api03-synthetic-personal-key';
  late List<Map> calls;
  late Map<String, dynamic> Function(Map) answer;

  Map<String, dynamic> state({
    bool connected = false,
    bool enabled = true,
    bool allowed = true,
    bool lost = false,
  }) => {
    'enabled': enabled,
    'allowed': allowed,
    'connected': connected,
    'lost': lost,
    'since': connected ? '2026-12-30T14:00:00Z' : null,
  };

  Future<void> show(WidgetTester t) async {
    calls = [];
    await t.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnthropicConnectionPanel(
              key: UniqueKey(),
              open: (_) {},
              request: (route, body) async {
                expect(route, 'agent');
                final data = jsonDecode(body) as Map;
                calls.add(data);
                return jsonEncode(answer(data));
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('connect, replace and disconnect without showing the key', (
    t,
  ) async {
    var connected = false;
    answer = (data) {
      if (data['action'] == 'connect') {
        if (data['key'] != secret) return {'error': 'key-invalid'};
        connected = true;
      }
      if (data['action'] == 'disconnect') connected = false;
      return state(connected: connected);
    };
    await show(t);
    expect(find.text('Not connected'), findsOneWidget);
    final field = find.byKey(const ValueKey('anthropic-key'));
    for (final key in ['sk-ant-wrong', ' $secret ']) {
      await t.tap(find.text('Connect Anthropic'));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).obscureText, isTrue);
      await t.enterText(field, key);
      await t.pump();
      await t.tap(find.text('Check and connect'));
      await t.pumpAndSettle();
      if (key == 'sk-ant-wrong') {
        expect(
          find.text('Anthropic does not accept this key.'),
          findsOneWidget,
        );
      }
    }
    expect(calls.last, {'action': 'connect', 'key': secret});
    expect(find.text('Connected since 2026-12-30'), findsOneWidget);
    expect(find.textContaining('sk-ant'), findsNothing);

    // The next dialog starts empty.
    await t.tap(find.text('Replace key'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(field).controller!.text, isEmpty);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();

    await t.tap(find.text('Disconnect'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Disconnect'));
    await t.pumpAndSettle();
    expect(calls.last, {'action': 'disconnect'});
    expect(find.text('Not connected'), findsOneWidget);
  });

  testWidgets('only offers what the account can use', (t) async {
    answer = (_) => state(allowed: false);
    await show(t);
    expect(find.text('Anthropic API'), findsNothing);

    // A former administrator can still remove the key.
    answer = (_) => state(allowed: false, connected: true);
    await show(t);
    expect(find.text('Replace key'), findsNothing);
    expect(find.text('Disconnect'), findsOneWidget);

    answer = (_) => state(enabled: false);
    await show(t);
    expect(find.text('Connect Anthropic'), findsNothing);
    expect(find.textContaining('Agent runs are off'), findsOneWidget);

    answer = (_) => state(lost: true);
    await show(t);
    expect(find.textContaining('can no longer be read'), findsOneWidget);
    expect(find.text('Connect Anthropic'), findsOneWidget);
  });
}
