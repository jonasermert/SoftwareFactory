import 'dart:convert';

import 'package:factory_windows/dashboard/automation/automation.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

  Future<void> open(WidgetTester t, {double width = 1100}) async {
    t.view.physicalSize = Size(width, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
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
      ),
    );
    await t.pumpAndSettle();
  }

  for (final width in [360.0, 1100.0]) {
    testWidgets(
      'a new key is shown once and waits for the first call at $width',
      (t) async {
        String? clipboard;
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData')
              clipboard = call.arguments['text'];
            return null;
          },
        );
        await open(t, width: width);
        expect(find.text('Also connected: other'), findsOneWidget);
        expect(find.text('Public address for n8n Cloud'), findsNothing);
        await t.tap(find.text('Create key'));
        await t.pumpAndSettle();
        expect(find.text(secret), findsOneWidget);
        expect(find.text('X-Factory-Automation'), findsOneWidget);
        expect(find.text('http://127.0.0.1:8765'), findsOneWidget);
        await t.tap(find.text('Copy key'));
        await t.pumpAndSettle();
        expect(clipboard, secret);
        expect(find.text('Copied'), findsOneWidget);
        expect(find.textContaining('Waiting for the first'), findsOneWidget);
        expect(t.takeException(), isNull);

        access = {...access, 'seen': '2026-12-25T10:05:00Z'};
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
        expect(find.textContaining('Last call from n8n'), findsOneWidget);
        final seen = calls.length;
        await t.pump(const Duration(seconds: 20));
        expect(calls, hasLength(seen));

        await t.tap(find.text('other'));
        await t.pumpAndSettle();
        await t.tap(find.text('app'));
        await t.pumpAndSettle();
        expect(find.text(secret), findsNothing);
      },
    );
  }

  testWidgets('replacing and disconnecting need a confirmation', (t) async {
    connected = true;
    access = {
      ...access,
      'created': '2026-12-25T10:00:00Z',
      'seen': '2026-12-25T10:05:00Z',
      'rejected': '2026-12-25T11:00:00Z',
    };
    await open(t);
    expect(find.textContaining('wrong or missing key'), findsOneWidget);
    for (final (button, action) in [
      ('Replace key', 'key'),
      ('Disconnect n8n', 'revoke'),
    ]) {
      final before = calls.length;
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(calls, hasLength(before));
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, button));
      await t.pumpAndSettle();
      expect(calls.last, {'project': 'app', 'action': action});
    }
    expect(find.text(secret), findsNothing);
    expect(find.text('Create key'), findsOneWidget);
  });

  testWidgets('the public address is saved, checked and explained', (t) async {
    connected = true;
    access = {
      ...access,
      'created': '2026-12-25T10:00:00Z',
      'seen': '2026-12-25T10:05:00Z',
    };
    await open(t);
    expect(find.text('Check address'), findsNothing);
    await t.enterText(find.byType(TextField).last, 'factory.example.com');
    await t.pump();
    fail = true;
    await t.tap(find.text('Save address'));
    await t.pumpAndSettle();
    expect(find.textContaining('Address not saved'), findsOneWidget);
    expect(find.textContaining('private details'), findsNothing);
    fail = false;
    await t.tap(find.text('Save address'));
    await t.pumpAndSettle();
    expect(calls.last['host'], 'factory.example.com');
    for (final (value, text) in [
      ('ok', 'dashboard stays closed'),
      ('open', 'Stop the tunnel'),
      ('host', 'refuses this address'),
      ('other', 'Another server'),
      ('unreachable', 'does not answer'),
    ]) {
      outcome = value;
      await t.tap(find.text('Check address'));
      await t.pumpAndSettle();
      expect(find.textContaining(text), findsOneWidget);
    }
  });

  testWidgets('settings of the server are explained, not editable', (t) async {
    connected = true;
    access = {
      ...access,
      'managed': true,
      'hostManaged': true,
      'host': 'factory.example.com',
      'seen': '2026-12-25T10:05:00Z',
    };
    await open(t);
    expect(find.textContaining('FACTORY_N8N_SHA256'), findsOneWidget);
    expect(find.textContaining('FACTORY_N8N_HOST'), findsOneWidget);
    for (final text in ['Create key', 'Replace key', 'Save address'])
      expect(find.text(text), findsNothing);
    expect(find.text('Check address'), findsOneWidget);
  });
}
