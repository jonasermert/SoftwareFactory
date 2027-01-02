import '../support.dart';
import 'pilot_fixture.dart';
import '../knowledge/knowledge_fixture.dart';
import 'analytics_fixture.dart';

import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';

const demoUser = {
  'name': 'admin',
  'display': 'Mira',
  'role': 'admin',
  'enabled': true,
  'sid': 1,
  'projects': [],
};
Future<String> fixture(String path, String body) async => jsonEncode({
  'user': demoUser,
  'agents': [],
  'projects': [
    for (final name in ['softwarefactory', 'demobutton', 'demoexpenses'])
      {
        'key': name,
        'type': name == 'softwarefactory'
            ? 'warp-factory'
            : name == 'demobutton'
            ? 'flutter-package'
            : 'flutter-app',
        'repository': 'sample_apps/$name',
      },
  ],
  'tasks': [
    for (var i = 0; i < 6; i++)
      {
        'id': 42 - i,
        'revision': 1,
        'project': ['softwarefactory', 'demobutton', 'demoexpenses'][i % 3],
        'title': [
          'Prepare for release',
          'Complementary Component Testing',
          'Checking CSV export',
          'Document CLI',
          'Adjusting contrasts',
          'Clean up test data',
        ][i],
        'priority': [
          'high',
          'normal',
          'critical',
          'normal',
          'low',
          'normal',
        ][i],
        'labels': [
          ['Release', 'RC 04'],
          ['Flutter'],
          ['Data'],
          ['Docs'],
          ['UI'],
          ['QA'],
        ][i],
        'state': ['todo', 'doing', 'done'][i ~/ 2],
        if (i == 2)
          'checklist': [
            {'title': 'UTF-8', 'done': true},
            {'title': 'Currency', 'done': false},
          ],
        if (i == 0) 'due': '2027-01-08',
      },
  ],
  'runs': [
    for (var i = 0; i < 18; i++)
      {
        'project': ['softwarefactory', 'demobutton', 'demoexpenses'][i % 3],
        'status': [4, 12].contains(i) ? 'failed' : 'passed',
        'head': (0xa23db7e - i * 134).toRadixString(16),
        'seconds': 17.4 + i,
        if (i % 3 != 0)
          'coverage': {
            'percent': i == 4 ? 73 : 86 + i % 4,
            'minimum': 80,
            'total': 100,
            'covered': i == 4 ? 73 : 86 + i % 4,
          },
        if (i == 4) 'diagnosis': 'coverage',
        if (i == 12) 'diagnosis': 'test',
        'recordedAt': '18.12.2026 · 10:30 UTC',
        'steps': [
          {
            'name': 'Tests',
            'status': i == 12 ? 'failed' : 'passed',
            'seconds': 10.2,
            'exitCode': i == 12 ? 1 : 0,
          },
        ],
      },
  ],
});

void main() {
  for (final size in [
    (width: 1280.0, height: 920.0),
    (width: 390.0, height: 844.0),
    (width: 320.0, height: 680.0),
  ]) {
    testDashboard('visit the areas at ${size.width} logical pixels', (
      tester,
    ) async {
      await tester.resize(size.width, size.height);
      var changed = false;
      await tester.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
          transport: (path, body) async {
            if (path == 'pilots') return pilotSnapshot;
            if (path == 'account')
              return jsonEncode({
                'user': demoUser,
                'users': [
                  demoUser,
                  {
                    'name': 'mira',
                    'display': 'Mira',
                    'role': 'operator',
                    'enabled': true,
                    'projects': ['softwarefactory', 'demobutton'],
                  },
                  {
                    'name': 'alex',
                    'display': 'Alex',
                    'role': 'developer',
                    'enabled': true,
                    'projects': ['demoexpenses'],
                  },
                  {
                    'name': 'review',
                    'display': 'Review',
                    'role': 'viewer',
                    'enabled': false,
                    'projects': [],
                  },
                ],
                'sessions': [],
                'audit': [],
              });
            if (path == 'knowledge')
              return sampleKnowledge(
                'softwarefactory',
                jsonDecode(body)['query'],
              );
            if (path == 'analytics') return sampleAnalytics();
            if (path == 'github')
              return jsonEncode({
                'status': 'ok',
                'repository': 'jonasermert/softwarefactory',
                'branch': 'main',
                'fetchedAt': '2026-12-18T12:15:00Z',
                'pulls': [
                  for (var i = 0; i < 4; i++)
                    {
                      'number': 48 - i,
                      'title': [
                        'Complementary project overview',
                        'Test search filters',
                        'Revise release notes',
                        'Archiving tasks',
                      ][i],
                      'sha': [
                        'ea6db821',
                        'bda146fc',
                        '511ccae3',
                        'c12ba37e',
                      ][i].padRight(40, '0'),
                      'state': i == 3 ? 'MERGED' : 'OPEN',
                      'review': [
                        'REVIEW_REQUIRED',
                        'CHANGES_REQUESTED',
                        'UNKNOWN',
                        'APPROVED',
                      ][i],
                      'draft': i == 2,
                      'date': '2026-12-18T1${2 - i ~/ 2}:0$i:00Z',
                    },
                ],
                'issues': [],
                'commits': [],
              });
            final original = await fixture(path, body);
            if (!changed) return original;
            final snapshot = jsonDecode(original);
            snapshot['runs'].insert(0, {
              'project': 'demobutton',
              'runId': 'new',
              'status': 'failed',
              'recordedAt': '18.12.2026 · 10:45 UTC',
              'head': 'e712cf4',
              'steps': [],
            });
            snapshot['tasks'].add({
              'id': 8,
              'project': 'softwarefactory',
              'state': 'todo',
              'title': 'Check release notes',
            });
            return jsonEncode(snapshot);
          },
        ),
      );
      await tester.pump();
      expect(see.text('Open board'), findsOneComponent);
      expect(see.text('16'), findsOneComponent);
      if (size.width == 1280) {
        await tester.tap(see.byTooltip('My account'));
        await tester.pump();
        await tester.tap(see.text('User'));
        await tester.pump();
        await tester.goBack();
        await tester.pump();
        await tester.tap(see.text('Tasks'));
        await tester.pump();
        await tester.tap(see.text('GitHub'));
        await tester.pump();
        await tester.tap(see.text('Analysis'));
        await tester.pump();
        await tester.tap(see.text('Knowledge'));
        await tester.pump();
        await tester.enterText(see.byType(TextField), 'Test coverage');
        await tester.tap(see.text('Search'));
        await tester.pump();
        await tester.tap(see.text('Projects'));
        await tester.pump();
        await tester.tap(see.text('Pilots'));
        await tester.pump();
        await tester.tap(see.text('Overview'));
        await tester.pump();
        await tester.tap(see.text('All runs'));
        await tester.pump();
        await tester.tap(see.withText(ChoiceChip, 'Error'));
        await tester.pump();
        changed = true;
        await tester.pump(const Duration(seconds: 16));
        await tester.pump();
        await tester.tap(
          see.where(
            (c) => c is IconButton && c.tooltip.startsWith('Communications'),
          ),
        );
        await tester.pump();
        await tester.goBack();
        await tester.show(
          FactoryApp(
            initialUri: Uri(path: '/'),
            key: const ValueKey('login'),
            transport: (_, _) async => '{"error":"login"}',
          ),
        );
        await tester.pump();
        expect(see.text('Sign in'), findsOneComponent);
      }
    });
  }
}
