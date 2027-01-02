import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/automation/automation.dart';

void main() {
  final secret = 'a1' * 32;
  late List<Map> calls;
  late Map<String, dynamic> access;
  late bool connected, fail;
  late String outcome;

  setUp(() {
    calls = [];
    connected = fail = false;
    outcome = 'ok';
    access = {
      'managed': false,
      'host': '',
      'hostManaged': false,
      'address': 'http://127.0.0.1:8765',
      'projects': ['other'],
    };
  });

  Future<String> answer(String route, String body) async {
    final data = jsonDecode(body) as Map;
    calls.add(data);
    if (fail && data['action'] != 'list') throw StateError('private details');
    switch (data['action']) {
      case 'key':
        connected = true;
        access = {...access, 'created': '2026-12-25T10:00:00Z'}..remove('seen');
      case 'revoke':
        connected = false;
      case 'address':
        access = {
          ...access,
          'host': data['host'],
          'address': 'https://${data['host']}',
        };
    }
    return jsonEncode({
      'desktop': false,
      'connected': connected,
      'access': access,
      'jobs': ['agents'],
      'runs': [],
      if (data['action'] == 'key') 'key': secret,
      if (data['action'] == 'check') 'check': outcome,
    });
  }

  Future<void> open(Tester t, {double width = 1100}) async {
    await t.resize(width, 1600);
    await t.show(
      TestApp(
        home: ScrollArea(
          child: AutomationPanel(
            initial: 'app',
            projects: const [
              {'key': 'app'},
              {'key': 'other'},
            ],
            request: answer,
          ),
        ),
      ),
    );
    await t.pump();
  }

  for (final width in [360.0, 1100.0]) {
    testDashboard(
      'a new key is shown once and waits for the first call at $width',
      (t) async {
        String? clipboard;
        writeClipboard = (text) async => clipboard = text;
        addTearDown(() => writeClipboard = null);

        await open(t, width: width);
        expect(see.text('Also connected: other'), findsOneComponent);
        expect(see.text('Public address for n8n Cloud'), findsNothing);
        await t.tap(see.text('Create key'));
        await t.pump();
        expect(see.text(secret), findsOneComponent);
        expect(see.text('X-Factory-Automation'), findsOneComponent);
        expect(see.text('http://127.0.0.1:8765'), findsOneComponent);
        await t.tap(see.text('Copy key'));
        await t.pump();
        expect(clipboard, secret);
        expect(see.text('Copied'), findsOneComponent);
        expect(see.textContaining('Waiting for the first'), findsOneComponent);

        access = {...access, 'seen': '2026-12-25T10:05:00Z'};
        await t.pump(const Duration(seconds: 5));
        await t.pump();
        expect(see.textContaining('Last call from n8n'), findsOneComponent);
        final seen = calls.length;
        await t.pump(const Duration(seconds: 20));
        expect(calls, hasLength(seen));

        await t.tap(see.text('other'));
        await t.pump();
        await t.tap(see.text('app'));
        await t.pump();
        expect(see.text(secret), findsNothing);
      },
    );
  }

  testDashboard('replacing and disconnecting need a confirmation', (t) async {
    connected = true;
    access = {
      ...access,
      'created': '2026-12-25T10:00:00Z',
      'seen': '2026-12-25T10:05:00Z',
      'rejected': '2026-12-25T11:00:00Z',
    };
    await open(t);
    expect(see.textContaining('wrong or missing key'), findsOneComponent);
    for (final (button, action) in [
      ('Replace key', 'key'),
      ('Disconnect n8n', 'revoke'),
    ]) {
      final before = calls.length;
      await t.tap(see.text(button));
      await t.pump();
      await t.tap(see.text('Cancel'));
      await t.pump();
      expect(calls, hasLength(before));
      await t.tap(see.text(button));
      await t.pump();
      await t.tap(see.withText(FilledButton, button));
      await t.pump();
      expect(calls.last, {'project': 'app', 'action': action});
    }
    expect(see.text(secret), findsNothing);
    expect(see.text('Create key'), findsOneComponent);
  });

  testDashboard('the public address is saved, checked and explained', (
    t,
  ) async {
    connected = true;
    access = {
      ...access,
      'created': '2026-12-25T10:00:00Z',
      'seen': '2026-12-25T10:05:00Z',
    };
    await open(t);
    expect(see.text('Check address'), findsNothing);
    await t.enterText(see.byType(TextField).last, 'factory.example.com');
    await t.pump();
    fail = true;
    await t.tap(see.text('Save address'));
    await t.pump();
    expect(see.textContaining('Address not saved'), findsOneComponent);
    expect(see.textContaining('private details'), findsNothing);
    fail = false;
    await t.tap(see.text('Save address'));
    await t.pump();
    expect(calls.last['host'], 'factory.example.com');
    for (final (value, text) in [
      ('ok', 'dashboard stays closed'),
      ('open', 'Stop the tunnel'),
      ('host', 'refuses this address'),
      ('other', 'Another server'),
      ('unreachable', 'does not answer'),
    ]) {
      outcome = value;
      await t.tap(see.text('Check address'));
      await t.pump();
      expect(see.textContaining(text), findsOneComponent);
    }
  });

  testDashboard('settings of the server are explained, not editable', (
    t,
  ) async {
    connected = true;
    access = {
      ...access,
      'managed': true,
      'hostManaged': true,
      'host': 'factory.example.com',
      'seen': '2026-12-25T10:05:00Z',
    };
    await open(t);
    expect(see.textContaining('FACTORY_N8N_SHA256'), findsOneComponent);
    expect(see.textContaining('FACTORY_N8N_HOST'), findsOneComponent);
    for (final text in ['Create key', 'Replace key', 'Save address'])
      expect(see.text(text), findsNothing);
    expect(see.text('Check address'), findsOneComponent);
  });
}
