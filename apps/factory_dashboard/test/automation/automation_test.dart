import '../support.dart';

import 'dart:async';
import 'dart:convert';

import 'package:factory_dashboard/automation/automation.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    testDashboard(
      'automation at $width keeps the selected project and acknowledges inbox items',
      (t) async {
        await t.resize(width, 1200);
        final calls = <Map>[];
        await t.show(
          TestApp(
            home: ScrollArea(
              child: AutomationPanel(
                initial: 'app',
                projects: const [
                  {'key': 'app'},
                  {'key': 'other'},
                ],
                request: (route, body) async {
                  expect(route, 'automation');
                  final data = jsonDecode(body);
                  calls.add(data);
                  return jsonEncode({
                    'desktop': width > 600,
                    'connected': false,
                    'jobs': [
                      'issues',
                      'pulls',
                      'quality',
                      'dependencies',
                      'release',
                      'agents',
                      'notifications',
                    ],
                    'runs': [
                      if (data['action'] != 'list')
                        {
                          'id': 'abc',
                          'job': 'notifications',
                          'time': '2026-12-23T12:00:00Z',
                          'source': 'Dashboard',
                          'status': 'review',
                          'read': data['action'] == 'read',
                          'message': 'Local inbox',
                          'count': 1,
                          'items': ['Check dependencies'],
                        },
                    ],
                  });
                },
              ),
            ),
          ),
        );
        await t.pump();
        expect(
          see.textContaining(width > 600 ? 'Desktop profile' : 'access is off'),
          findsOneComponent,
        );
        await t.tap(see.text('Local notifications'));
        await t.pump();
        expect(see.text('Inbox · 1 unread'), findsOneComponent);
        expect(see.text('Check dependencies'), findsOneComponent);
        await t.tap(see.text('Mark as read'));
        await t.pump();
        expect(see.text('Inbox · 0 unread'), findsOneComponent);
        await t.tap(see.text('other'));
        await t.pump();
        expect(see.text('Check dependencies'), findsNothing);
        expect(calls, [
          {'project': 'app', 'action': 'list'},
          {'project': 'app', 'action': 'run', 'job': 'notifications'},
          {'project': 'app', 'action': 'read', 'id': 'abc'},
          {'project': 'other', 'action': 'list'},
        ]);
      },
    );
  }
  testDashboard(
    'late response cannot replace a different project or an access failure',
    (t) async {
      final first = Completer<String>();
      await t.show(
        TestApp(
          home: AutomationPanel(
            projects: const [
              {'key': 'one'},
              {'key': 'two'},
            ],
            request: (_, body) async {
              if (jsonDecode(body)['project'] == 'one') return first.future;
              throw StateError('sensitive backend details');
            },
          ),
        ),
      );
      await t.tap(see.text('two'));
      await t.pump();
      first.complete(
        jsonEncode({
          'jobs': ['release'],
          'runs': [],
        }),
      );
      await t.pump();
      expect(see.textContaining('Automation unavailable'), findsOneComponent);
      expect(see.textContaining('sensitive'), findsNothing);
      expect(see.text('Release verification'), findsNothing);
    },
  );
}
