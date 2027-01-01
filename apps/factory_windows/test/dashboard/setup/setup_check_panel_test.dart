import 'dart:convert';

import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:factory_windows/dashboard/setup/setup_check_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/checks_test.dart' show start;

void main() {
  testWidgets('Desktop rechecks and only exports fixed fields', (t) async {
    await t.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => t.binding.setSurfaceSize(null));
    String saved = '';
    var attempts = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SetupCheckPanel(
              request: (path, body) async {
                expect(path, 'overview');
                expect(jsonDecode(body), {'action': 'setupCheck'});
                attempts++;
                return jsonEncode({
                  'schema': 'softwarefactory.setup.v1',
                  'host': 'windows',
                  'at': '2026-12-19T13:00:00Z',
                  'user': 'private-user',
                  'checks': [
                    {
                      'id': 'flutter',
                      'state': attempts == 1 ? 'optional' : 'ok',
                      'name': 'Flutter SDK',
                      'next': 'Path C:/Users/private-user/secret',
                      'token': 'secret',
                    },
                  ],
                });
              },
              save: (format, contents) {
                expect(format, 'setup');
                saved = contents;
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Flutter SDK · Restricted'), findsOneWidget);
    await t.tap(find.text('Export diagnostics'));
    expect(jsonDecode(saved), {
      'schema': 'softwarefactory.setup.v1',
      'host': 'windows',
      'at': '2026-12-19T13:00:00Z',
      'checks': [
        {'id': 'flutter', 'state': 'optional'},
      ],
    });
    await t.tap(find.text('Check again'));
    await t.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Flutter SDK · Ready'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Missing SDK blocks only check starts until reloaded', (t) async {
    var missing = true;
    final requests = <Map>[];
    await start(t, (args) async {
      requests.add(args);
      return {
        'history': [],
        'startIssue': missing ? 'sdk' : null,
        'output': 'Previous test run',
      };
    });
    final run = find.widgetWithText(FilledButton, 'flutter test');
    expect(t.widget<FilledButton>(run).onPressed, isNull);
    expect(find.textContaining('Flutter missing in the PATH'), findsOneWidget);
    expect(find.text('Previous test run'), findsOneWidget);
    missing = false;
    await t.ensureVisible(find.text('Refresh'));
    await t.tap(find.text('Refresh'));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(run).onPressed, isNotNull);
    expect(find.text('Previous test run'), findsOneWidget);
    expect(find.textContaining('Flutter missing in the PATH'), findsNothing);
    expect(requests.map((r) => r['action']), ['status', 'status']);
    expect(find.textContaining('flutter test --no-pub'), findsNothing);
  });
  testWidgets(
    'browser separates the server and local results and exports only codes',
    (t) async {
      String? saved;
      String host = 'server';
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          theme: factoryTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: SetupCheckPanel(
                browser: (files: false, downloads: true),
                request: (path, body) async => jsonEncode({
                  'schema': 'softwarefactory.setup.v1',
                  'host': host,
                  'at': '2026-03-01T00:00:00Z',
                  'checks': [
                    {
                      'id': 'board',
                      'name': 'Task database',
                      'state': 'ok',
                      'next': 'Private path',
                      'account': 'hidden',
                    },
                  ],
                }),
                save: (format, contents) => saved = contents,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Server'), findsOneWidget);
      expect(find.text('Browser'), findsOneWidget);
      expect(find.text('Report import · Restricted'), findsOneWidget);
      await t.tap(find.text('Export diagnostics'));
      expect(jsonDecode(saved!), {
        'schema': 'softwarefactory.setup.v1',
        'host': 'server',
        'at': '2026-03-01T00:00:00Z',
        'checks': [
          {'id': 'board', 'state': 'ok'},
        ],
        'browser': [
          {'id': 'session', 'state': 'ok'},
          {'id': 'files', 'state': 'optional'},
          {'id': 'downloads', 'state': 'ok'},
        ],
      });
      host = 'windows';
      await t.tap(find.text('Check again'));
      await t.pumpAndSettle();
      expect(find.text('Browser'), findsNothing);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Export diagnostics'),
            )
            .onPressed,
        isNull,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('browser without blob downloads disables diagnostic export', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SetupCheckPanel(
              browser: (files: true, downloads: false),
              request: (path, body) async => jsonEncode({
                'schema': 'softwarefactory.setup.v1',
                'host': 'server',
                'at': '2026-03-01T00:00:00Z',
                'checks': [
                  {
                    'id': 'board',
                    'name': 'Tasks',
                    'state': 'ok',
                    'next': 'Ready',
                  },
                ],
              }),
              save: (_, __) => fail('Unsupported download'),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('File export · Restricted'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Export diagnostics'),
          )
          .onPressed,
      isNull,
    );
  });
}
