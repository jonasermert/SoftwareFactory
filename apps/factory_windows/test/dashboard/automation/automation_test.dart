import 'dart:async';
import 'dart:convert';

import 'package:factory_windows/dashboard/automation/automation.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'automation at $width keeps the selected project and acknowledges inbox items',
      (t) async {
        t.view.physicalSize = Size(width, 1200);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final calls = <Map>[];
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
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.textContaining(
            width > 600 ? 'Desktop profile' : 'access is off',
          ),
          findsOneWidget,
        );
        await t.tap(find.text('Local notifications'));
        await t.pumpAndSettle();
        expect(find.text('Inbox · 1 unread'), findsOneWidget);
        expect(find.text('Check dependencies'), findsOneWidget);
        await t.tap(find.text('Mark as read'));
        await t.pumpAndSettle();
        expect(find.text('Inbox · 0 unread'), findsOneWidget);
        await t.tap(find.text('other'));
        await t.pumpAndSettle();
        expect(find.text('Check dependencies'), findsNothing);
        expect(calls, [
          {'project': 'app', 'action': 'list'},
          {'project': 'app', 'action': 'run', 'job': 'notifications'},
          {'project': 'app', 'action': 'read', 'id': 'abc'},
          {'project': 'other', 'action': 'list'},
        ]);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'late response cannot replace a different project or an access failure',
    (t) async {
      final first = Completer<String>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutomationPanel(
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
        ),
      );
      await t.tap(find.text('two'));
      await t.pump();
      first.complete(
        jsonEncode({
          'jobs': ['release'],
          'runs': [],
        }),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Automation unavailable'), findsOneWidget);
      expect(find.textContaining('sensitive'), findsNothing);
      expect(find.text('Release verification'), findsNothing);
    },
  );
}
