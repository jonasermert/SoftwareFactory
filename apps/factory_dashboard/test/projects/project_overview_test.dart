import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';
import 'package:factory_dashboard/projects/project_overview.dart';

import '../quality/preview_test.dart' show fixture;

const date = '2026-12-18T12:15:00Z';
const sha = 'a6711bcc56f43235d8e6e9a1f48ca890714ab9d1';
Map<String, dynamic> project(
  String name, {
  int changes = 0,
  String? fail,
  int pulls = 0,
  int issues = 0,
  bool stale = false,
}) => {
  'key': name.toLowerCase(),
  'repository': 'sample_apps/$name',
  'available': true,
  'github': {
    'status': stale ? 'stale' : 'ok',
    'pulls': pulls,
    'issues': issues,
    'fetchedAt': date,
  },
  'local': {
    'directory': '/work/$name',
    'commit': sha,
    'branch': changes > 0 ? 'feature/meal-plan' : 'main',
    'changes': changes,
  },
  'checks': {
    for (final mode in ['test', 'analyze'])
      mode: {
        'status': mode == fail ? 'failed' : 'passed',
        'started': date,
        'commit': sha,
        'changes': 0,
      },
  },
};

void main() {
  test('check failures are independent, stale and dirty projects are distinguished', () {
    final row = project(
      'Demo',
      fail: 'test',
      changes: 2,
      issues: 4,
      pulls: 2,
      stale: true,
    );
    expect(
      overviewFlags(row),
      containsAll([
        'Action needed',
        'Test errors',
        'Error',
        'Check access',
        'Pull Requests',
        'Issues',
        'Changes',
      ]),
    );
    expect(overviewFlags(row), isNot(contains('Analysis errors')));
    expect(overviewFlags(project('Clean')), contains('Passed'));
    expect(
      overviewFlags(project('Dirty', changes: 1)),
      isNot(contains('Passed')),
    );
    final changed = project('Changed');
    changed['local']['commit'] = 'abcdef';
    expect(overviewFlags(changed), contains('Check revision'));
    expect(
      overviewFlags({...row, 'checks': <String, dynamic>{}}),
      contains('Unchecked'),
    );
  });
  testDashboard('project overview and actions', (t) async {
    await t.resize(1360, 1120);
    final rows = [
      project('demomeals', changes: 3, fail: 'test', issues: 2, pulls: 1),
      project('Library'),
      project('demonested', stale: true, issues: 1),
    ];
    final data = jsonDecode(await fixture('snapshot', ''));
    data['projects'] = [
      for (final row in rows)
        {
          'key': row['key'],
          'repository': row['repository'],
          'type': 'flutter-app',
        },
    ];
    final calls = <Map>[];
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (path, body) async {
          if (path == 'snapshot') return jsonEncode(data);
          final payload = jsonDecode(body);
          calls.add(payload);
          if (path == 'checks') return '{"history":[]}';
          if (payload['action'] == 'open') return '{"ok":true}';
          return jsonEncode({
            'tools': true,
            'configured': true,
            'rows': rows,
            'running': false,
          });
        },
      ),
    );
    await t.pump();
    await t.tap(see.text('Projects'));
    await t.pump();
    await t.tap(see.text('Project overview'));
    await t.pump();
    expect(see.text('demomeals'), findsOneComponent);
    expect(see.textContaining('Last known state'), findsOneComponent);
    expect(see.textContaining('Dashboard machine'), findsOneComponent);
    await t.tap(see.text('Test errors · 1'));
    await t.pump();
    expect(see.text('Library'), findsNothing);
    await t.tap(see.text('Cursor'));
    await t.pump();
    expect(calls.last['editor'], 'Cursor.exe');
    expect(calls.last['key'], 'demomeals');
    await t.tap(see.text('Flutter tests'));
    await t.pump();
    expect(calls.last['action'], 'status');
    expect(see.text('flutter analyze'), findsOneComponent);
    await t.tap(see.byTooltip('Close'));
    await t.pump();
    await t.tap(
      see.descendant(
        of: see.byType(ProjectOverview),
        matching: see.text('Tasks'),
      ),
    );
    await t.pump();
    expect(see.text('Project overview'), findsNothing);
  });
  testDashboard(
    'narrow read-only view drops unassigned data and filters by name',
    (t) async {
      await t.resize(360, 820);
      final row = project('Library')..remove('local');
      await t.show(
        TestApp(
          home: ScrollArea(
            child: ProjectOverview(
              admin: false,
              projects: [row],
              navigate: (_, __) {},
              request: (_, __) async => jsonEncode({
                'rows': [row, project('Hidden')],
                'tools': true,
              }),
            ),
          ),
        ),
      );
      await t.pump();
      expect(see.text('Hidden'), findsNothing);
      expect(see.text('Cursor'), findsNothing);
      expect(see.text('Flutter tests'), findsNothing);
      await t.enterText(see.byType(TextField), 'xxx');
      await t.pump();
      expect(see.textContaining('No suitable'), findsOneComponent);
    },
  );
}
