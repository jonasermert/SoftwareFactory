import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/setup/setup_check_panel.dart';

import '../quality/checks_test.dart' show start;

void main() {
  testDashboard('Desktop rechecks and only exports fixed fields', (t) async {
    await t.resize(360, 740);
    String saved = '';
    var attempts = 0;
    await t.show(
      TestApp(
        home: ScrollArea(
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
    );
    await t.pump();
    expect(see.text('Flutter SDK · Restricted'), findsOneComponent);
    await t.tap(see.text('Export diagnostics'));
    expect(jsonDecode(saved), {
      'schema': 'softwarefactory.setup.v1',
      'host': 'windows',
      'at': '2026-12-19T13:00:00Z',
      'checks': [
        {'id': 'flutter', 'state': 'optional'},
      ],
    });
    await t.tap(see.text('Check again'));
    await t.pump();
    expect(attempts, 2);
    expect(see.text('Flutter SDK · Ready'), findsOneComponent);
  });
  testDashboard('Missing SDK blocks only check starts until reloaded', (
    t,
  ) async {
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
    final run = see.withText(FilledButton, 'flutter test');
    expect(t.component<FilledButton>(run).onPressed, isNull);
    expect(
      see.textContaining('Flutter missing in the PATH'),
      findsOneComponent,
    );
    expect(see.text('Previous test run'), findsOneComponent);
    missing = false;
    await t.tap(see.text('Refresh'));
    await t.pump();
    expect(t.component<FilledButton>(run).onPressed, isNotNull);
    expect(see.text('Previous test run'), findsOneComponent);
    expect(see.textContaining('Flutter missing in the PATH'), findsNothing);
    expect(requests.map((r) => r['action']), ['status', 'status']);
    expect(see.textContaining('flutter test --no-pub'), findsNothing);
  });
  testDashboard(
    'browser separates the server and local results and exports only codes',
    (t) async {
      String? saved;
      String host = 'server';
      await t.resize(390, 844);
      await t.show(
        TestApp(
          home: ScrollArea(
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
      );
      await t.pump();
      expect(see.text('Server'), findsOneComponent);
      expect(see.text('Browser'), findsOneComponent);
      expect(see.text('Report import · Restricted'), findsOneComponent);
      await t.tap(see.text('Export diagnostics'));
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
      await t.tap(see.text('Check again'));
      await t.pump();
      expect(see.text('Browser'), findsNothing);
      expect(
        t
            .component<FilledButton>(
              see.withText(FilledButton, 'Export diagnostics'),
            )
            .onPressed,
        isNull,
      );
    },
  );
  testDashboard('browser without blob downloads disables diagnostic export', (
    t,
  ) async {
    await t.show(
      TestApp(
        home: ScrollArea(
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
    );
    await t.pump();
    expect(see.text('File export · Restricted'), findsOneComponent);
    expect(
      t
          .component<FilledButton>(
            see.withText(FilledButton, 'Export diagnostics'),
          )
          .onPressed,
      isNull,
    );
  });
}
