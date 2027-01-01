import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/automation/anthropic_connection.dart';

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

  Future<void> show(Tester t) async {
    calls = [];
    await t.resize(430, 900);
    await t.show(
      TestApp(
        home: ScrollArea(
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
    );
    await t.pump();
  }

  testDashboard('connect, replace and disconnect without showing the key', (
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
    expect(see.text('Not connected'), findsOneComponent);
    final field = see.byKey(const ValueKey('anthropic-key'));
    for (final key in ['sk-ant-wrong', ' $secret ']) {
      await t.tap(see.text('Connect Anthropic'));
      await t.pump();
      expect(t.component<TextField>(field).obscureText, isTrue);
      await t.enterText(field, key);
      await t.pump();
      await t.tap(see.text('Check and connect'));
      await t.pump();
      if (key == 'sk-ant-wrong') {
        expect(
          see.text('Anthropic does not accept this key.'),
          findsOneComponent,
        );
      }
    }
    expect(calls.last, {'action': 'connect', 'key': secret});
    expect(see.text('Connected since 2026-12-30'), findsOneComponent);
    expect(see.textContaining('sk-ant'), findsNothing);

    // The next dialog starts empty.
    await t.tap(see.text('Replace key'));
    await t.pump();
    expect(t.component<TextField>(field).controller!.text, isEmpty);
    await t.tap(see.text('Cancel'));
    await t.pump();

    await t.tap(see.text('Disconnect'));
    await t.pump();
    await t.tap(see.withText(FilledButton, 'Disconnect'));
    await t.pump();
    expect(calls.last, {'action': 'disconnect'});
    expect(see.text('Not connected'), findsOneComponent);
  });

  testDashboard('only offers what the account can use', (t) async {
    answer = (_) => state(allowed: false);
    await show(t);
    expect(see.text('Anthropic API'), findsNothing);

    // A former administrator can still remove the key.
    answer = (_) => state(allowed: false, connected: true);
    await show(t);
    expect(see.text('Replace key'), findsNothing);
    expect(see.text('Disconnect'), findsOneComponent);

    answer = (_) => state(enabled: false);
    await show(t);
    expect(see.text('Connect Anthropic'), findsNothing);
    expect(see.textContaining('Agent runs are off'), findsOneComponent);

    answer = (_) => state(lost: true);
    await show(t);
    expect(see.textContaining('can no longer be read'), findsOneComponent);
    expect(see.text('Connect Anthropic'), findsOneComponent);
  });
}
