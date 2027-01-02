import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/projects/checkouts.dart';
import 'package:factory_dashboard/dashboard.dart';

import '../quality/preview_test.dart' show fixture;

final projects = [
  for (final name in ['demobooks', 'demomeals', 'demonested'])
    {
      'key': name.toLowerCase(),
      'repository': 'sample_apps/$name',
      'type': 'flutter-app',
    },
];

final rows = [
  for (final (i, p) in projects.indexed)
    {
      'key': p['key'],
      'path':
          'C:\\Users\\You\\IdeaProjects\\${p["repository"]!.split("/").last}',
      'directory':
          'C:\\Users\\You\\IdeaProjects\\${p["repository"]!.split("/").last}${i == 2 ? "\\app" : ""}',
      'branch': i == 1 ? 'feature/meal-plan' : 'main',
      'changes': i == 1 ? 3 : 0,
    },
];

void main() {
  testDashboard('scan and map without offering an editor', (t) async {
    final calls = <Map>[];
    final links = <String, String>{};
    await t.show(
      TestApp(
        home: ScrollArea(
          child: CheckoutPanel(
            projects: projects,
            pick: (_) async => 'C:/projects',
            request: (path, body) async {
              final payload = jsonDecode(body);
              calls.add(payload);
              final action = payload['action'];
              if (action == 'link') links[payload['key']] = payload['path'];
              if (action == 'unlink') links.clear();
              return jsonEncode({
                'running': action == 'scan',
                'count': 1,
                'links': links,
                'rows': action == 'refresh' || action == 'unlink'
                    ? []
                    : [rows.first],
              });
            },
          ),
        ),
      ),
    );
    await t.pump();
    expect(calls.single['action'], 'refresh');
    await t.tap(see.text('Scan folders'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(calls[1]['path'], 'C:/projects');
    expect(see.text('Cursor'), findsNothing);
    await t.tap(see.text('Link checkout'));
    await t.pump();
    expect(links['demobooks'], rows.first['path']);
    expect(see.text('Cursor'), findsNothing);
    await t.tap(see.text('Unlink checkout'));
    await t.pump();
    expect(links, isEmpty);
  });

  testDashboard(
    'missing links cannot launch and replacements require confirmation',
    (t) async {
      final actions = <String>[];
      await t.show(
        TestApp(
          home: ScrollArea(
            child: CheckoutPanel(
              projects: projects,
              pick: (_) async => 'C:/other',
              request: (path, body) async {
                final action = jsonDecode(body)['action'];
                actions.add(action);
                return jsonEncode({
                  'running': false,
                  'count': 1,
                  'links': {'demobooks': 'C:/old'},
                  'rows': [
                    if (action == 'refresh')
                      {'key': 'demobooks', 'path': 'C:/old', 'error': 'missing'}
                    else
                      rows.first,
                  ],
                });
              },
            ),
          ),
        ),
      );
      await t.pump();
      expect(see.textContaining('Check drive and path'), findsOneComponent);
      expect(see.text('Cursor'), findsNothing);
      await t.tap(see.text('Scan folders'));
      await t.pump();
      await t.tap(see.text('Switch checkout'));
      await t.pump();
      await t.tap(see.text('Cancel'));
      await t.pump();
      expect(actions, ['refresh', 'scan']);
    },
  );
  for (final role in ['admin', 'viewer']) {
    testDashboard('local checkouts for $role', (t) async {
      await t.resize(1360, 1100);
      final data = jsonDecode(await fixture('snapshot', ''));
      data['user']['role'] = role;
      data['projects'] = projects;
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),

          transport: (path, body) async => jsonEncode(
            path == 'checkouts'
                ? {
                    'links': {for (final r in rows) r['key']: r['path']},
                    'rows': rows,
                    'count': 3,
                    'running': false,
                  }
                : data,
          ),
        ),
      );
      await t.pump();
      await t.tap(see.text('Projects'));
      await t.pump();
      if (role == 'viewer') {
        expect(see.text('Checkouts'), findsNothing);
        return;
      }
      await t.tap(see.text('Checkouts'));
      await t.pump();
      expect(see.text('3 Changes'), findsOneComponent);
      expect(see.textContaining('\\app'), findsOneComponent);
    });
  }

  testDashboard('clone a project that has no folder yet', (t) async {
    await t.resize(1360, 1100);
    final calls = <Map>[];
    var links = <String, String>{'demobooks': '/home/you/demobooks'};
    Map<String, dynamic>? clone;
    String? failure;
    await t.show(
      TestApp(
        home: ScrollArea(
          child: CheckoutPanel(
            projects: [
              ...projects,
              {
                'key': 'tool',
                'repository': 'sample_apps/tool',
                'type': 'dart-cli',
              },
            ],
            pick: (_) async => fail('The scan dialog must stay closed'),
            pickTarget: (_) async => '/home/you',
            request: (path, body) async {
              final payload = jsonDecode(body) as Map;
              calls.add(payload);
              if (payload['action'] == 'clone')
                clone = {'key': 'demomeals', 'step': 'clone', 'percent': 40};
              return jsonEncode({
                'running': clone != null,
                'clone': clone,
                'links': links,
                'rows': [],
                'count': 0,
                'tools': true,
                'failure': failure,
              });
            },
          ),
        ),
      ),
    );
    await t.pump();
    await t.tap(see.text('Clone project'));
    await t.pump();
    expect(see.text('sample_apps/demobooks'), findsNothing);
    expect(see.text('sample_apps/tool'), findsNothing);
    expect(see.text('sample_apps/demonested'), findsOneComponent);
    await t.enterText(see.byType(TextField).last, 'MEALS');
    await t.pump();
    expect(see.text('sample_apps/demonested'), findsNothing);
    await t.tap(see.text('sample_apps/demomeals'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(calls.last, {
      'action': 'clone',
      'key': 'demomeals',
      'path': '/home/you',
    });
    expect(see.text('Cloning demomeals · 40%'), findsOneComponent);
    expect(see.text('Clone project'), findsNothing);
    clone = {'key': 'demomeals', 'step': 'packages'};
    await t.pump(const Duration(milliseconds: 600));
    await t.pump();
    expect(see.text('Installing packages for demomeals'), findsOneComponent);
    clone = null;
    failure = 'packages';
    links = {...links, 'demomeals': '/home/you/demomeals'};
    await t.pump(const Duration(milliseconds: 600));
    await t.pump();
    expect(see.textContaining('Run flutter pub get'), findsOneComponent);
  });

  testDashboard('a Docker image without Flutter offers no checks', (t) async {
    await t.show(
      TestApp(
        home: ScrollArea(
          child: CheckoutPanel(
            projects: projects,
            pick: (_) async => null,
            request: (_, body) async => jsonEncode({
              'running': false,
              'count': 2,
              'links': {'demobooks': '/projects/demobooks'},
              'tools': true,
              'flutter': false,
              'rows': [
                {...rows.first, 'path': '/projects/demobooks'},
                {'key': null, 'path': '/projects/other', 'error': 'owner'},
              ],
            }),
          ),
        ),
      ),
    );
    await t.pump();
    expect(see.textContaining('has no Flutter'), findsOneComponent);
    expect(see.text('Unlink checkout'), findsOneComponent);
    expect(see.text('Flutter tests'), findsNothing);
    expect(see.textContaining('another user account'), findsOneComponent);
  });

  testDashboard('connect a server folder in the web dashboard', (t) async {
    await t.resize(1360, 1100);
    final links = <String, String>{};
    final data = jsonDecode(await fixture('snapshot', ''));
    data['user']['role'] = 'admin';
    data['projects'] = projects;
    final calls = <Map>[];
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (path, body) async {
          if (path == 'overview')
            return jsonEncode({
              'rows': [],
              'running': false,
              'configured': links.isNotEmpty,
              'tools': false,
            });
          if (path != 'checkouts') return jsonEncode(data);
          final payload = jsonDecode(body) as Map;
          calls.add(payload);
          if (payload['action'] == 'browse') {
            final path = payload['path'] ?? '/home/you';
            if (path == '/nowhere') return jsonEncode({'error': 'missing'});
            return jsonEncode({
              'path': path,
              'parent': path == '/' ? null : '/',
              'folders': [
                if (path == '/home/you')
                  {'name': 'projects', 'path': '/home/you/projects'},
              ],
              'more': false,
            });
          }
          if (payload['action'] == 'link')
            links[payload['key']] = payload['path'];
          return jsonEncode({
            'running': false,
            'count': 1,
            'links': links,
            'tools': false,
            'rows': [
              if (payload['action'] != 'refresh')
                {...rows.first, 'path': '/home/you/projects/demobooks'},
            ],
          });
        },
      ),
    );
    await t.pump();
    await t.tap(see.text('Projects'));
    await t.pump();
    await t.tap(see.text('Project overview'));
    await t.pump();
    await t.tap(see.text('Connect project'));
    await t.pump();
    expect(see.textContaining('Flutter checks are off'), findsOneComponent);
    await t.tap(see.text('Scan folders'));
    await t.pump();
    await t.enterText(
      see.withText(TextField, 'Folder on the server'),
      '/nowhere',
    );
    await t.submit();
    await t.pump();
    expect(
      see.text('This folder does not exist on the server.'),
      findsOneComponent,
    );
    await t.tap(see.text('projects'));
    await t.pump();
    expect(see.text('No subfolders.'), findsOneComponent);
    await t.tap(see.text('Search this folder'));
    await t.pump();
    expect(calls.last, {'action': 'scan', 'path': '/home/you/projects'});
    await t.tap(see.text('Link checkout'));
    await t.pump();
    expect(links, {'demobooks': '/home/you/projects/demobooks'});
    expect(see.text('Unlink checkout'), findsOneComponent);
    expect(see.text('Flutter tests'), findsNothing);
    expect(see.text('Cursor'), findsNothing);
  });

  testDashboard('explain folders that the operator has fixed', (t) async {
    await t.show(
      TestApp(
        home: CheckoutPanel(
          projects: projects,
          pick: (_) async => null,
          request: (_, _) async => jsonEncode({'error': 'managed'}),
        ),
      ),
    );
    await t.pump();
    expect(see.textContaining('FACTORY_WEB_CHECKOUTS'), findsOneComponent);
    expect(see.text('Scan folders'), findsNothing);
  });
}
