import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/projects/checkouts.dart';
import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/setup/storage_panel.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets('scan, map and launch only the explicitly selected editor', (
    t,
  ) async {
    final calls = <Map>[];
    final links = <String, String>{};
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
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
      ),
    );
    await t.pumpAndSettle();
    expect(calls.single['action'], 'refresh');
    await t.tap(find.text('Scan folders'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(calls[1]['path'], 'C:/projects');
    expect(find.text('Cursor'), findsNothing);
    await t.tap(find.text('Link checkout'));
    await t.pumpAndSettle();
    expect(links['demobooks'], rows.first['path']);
    await t.tap(find.text('Cursor'));
    await t.pumpAndSettle();
    expect(calls.last, {
      'action': 'open',
      'key': 'demobooks',
      'editor': 'Cursor.exe',
    });
    await t.tap(find.text('IntelliJ IDEA'));
    await t.pumpAndSettle();
    expect(calls.last['editor'], 'idea64.exe');
    await t.tap(find.text('Unlink checkout'));
    await t.pumpAndSettle();
    expect(links, isEmpty);
  });

  testWidgets(
    'missing links cannot launch and replacements require confirmation',
    (t) async {
      final actions = <String>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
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
                        {
                          'key': 'demobooks',
                          'path': 'C:/old',
                          'error': 'missing',
                        }
                      else
                        rows.first,
                    ],
                  });
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Check drive and path'), findsOneWidget);
      expect(find.text('Cursor'), findsNothing);
      await t.tap(find.text('Scan folders'));
      await t.pumpAndSettle();
      await t.tap(find.text('Switch checkout'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(actions, ['refresh', 'scan']);
    },
  );
  for (final role in ['admin', 'viewer']) {
    testWidgets('local checkouts for $role', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1360, 1100);
      addTearDown(t.view.reset);
      final out = Platform.environment['FACTORY_PREVIEWS'];
      if (out != null)
        await t.runAsync(() async {
          for (final name in ['Geist', 'GeistMono', 'MaterialIcons']) {
            final path = name == 'MaterialIcons'
                ? 'fonts/MaterialIcons-Regular.otf'
                : 'assets/fonts/$name.ttf';
            await (FontLoader(name)..addFont(rootBundle.load(path))).load();
          }
        });
      final key = GlobalKey();
      final data = jsonDecode(await fixture('snapshot', ''));
      data['user']['role'] = role;
      data['projects'] = projects;
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FactoryApp(
            desktopSetup: true,
            files: DesktopFiles(
              pickCheckout: () async => null,
              pickDatabase: () async => null,
              pickDirectory: null,
              selectDirectory: (_) async {},
            ),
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
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Projects'));
      await t.pumpAndSettle();
      if (role == 'viewer') {
        expect(find.text('Checkouts'), findsNothing);
        return;
      }
      await t.tap(find.text('Checkouts'));
      await t.pumpAndSettle();
      expect(find.text('3 Changes'), findsOneWidget);
      expect(find.textContaining('\\app'), findsOneWidget);
      if (out != null)
        await t.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$out/windows-checkouts.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
    });
  }

  testWidgets('clone a project that has no folder yet', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1360, 1100);
    addTearDown(t.view.reset);
    final calls = <Map>[];
    var links = <String, String>{'demobooks': '/home/you/demobooks'};
    Map<String, dynamic>? clone;
    String? failure;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CheckoutPanel(
              web: true,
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
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Clone project'));
    await t.pumpAndSettle();
    expect(find.text('sample_apps/demobooks'), findsNothing);
    expect(find.text('sample_apps/tool'), findsNothing);
    expect(find.text('sample_apps/demonested'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'MEALS');
    await t.pumpAndSettle();
    expect(find.text('sample_apps/demonested'), findsNothing);
    await t.tap(find.text('sample_apps/demomeals'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(calls.last, {
      'action': 'clone',
      'key': 'demomeals',
      'path': '/home/you',
    });
    expect(find.text('Cloning demomeals · 40%'), findsOneWidget);
    expect(find.text('Clone project'), findsNothing);
    clone = {'key': 'demomeals', 'step': 'packages'};
    await t.pump(const Duration(milliseconds: 600));
    await t.pump();
    expect(find.text('Installing packages for demomeals'), findsOneWidget);
    clone = null;
    failure = 'packages';
    links = {...links, 'demomeals': '/home/you/demomeals'};
    await t.pump(const Duration(milliseconds: 600));
    await t.pumpAndSettle();
    expect(find.textContaining('Run flutter pub get'), findsOneWidget);
  });

  testWidgets('a Docker image without Flutter offers no checks', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CheckoutPanel(
              web: true,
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
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('has no Flutter'), findsOneWidget);
    expect(find.text('Unlink checkout'), findsOneWidget);
    expect(find.text('Flutter tests'), findsNothing);
    expect(find.textContaining('another user account'), findsOneWidget);
  });

  testWidgets('connect a server folder in the web dashboard', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1360, 1100);
    addTearDown(t.view.reset);
    final links = <String, String>{};
    final data = jsonDecode(await fixture('snapshot', ''));
    data['user']['role'] = 'admin';
    data['projects'] = projects;
    final calls = <Map>[];
    await t.pumpWidget(
      FactoryApp(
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
    await t.pumpAndSettle();
    await t.tap(find.text('Projects'));
    await t.pumpAndSettle();
    await t.tap(find.text('Project overview'));
    await t.pumpAndSettle();
    await t.tap(find.text('Connect project'));
    await t.pumpAndSettle();
    expect(find.textContaining('Flutter checks are off'), findsOneWidget);
    await t.tap(find.text('Scan folders'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'Folder on the server'),
      '/nowhere',
    );
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(
      find.text('This folder does not exist on the server.'),
      findsOneWidget,
    );
    await t.tap(find.text('projects'));
    await t.pumpAndSettle();
    expect(find.text('No subfolders.'), findsOneWidget);
    await t.tap(find.text('Search this folder'));
    await t.pumpAndSettle();
    expect(calls.last, {'action': 'scan', 'path': '/home/you/projects'});
    await t.tap(find.text('Link checkout'));
    await t.pumpAndSettle();
    expect(links, {'demobooks': '/home/you/projects/demobooks'});
    expect(find.text('Unlink checkout'), findsOneWidget);
    expect(find.text('Flutter tests'), findsNothing);
    expect(find.text('Cursor'), findsNothing);
  });

  testWidgets('explain folders that the operator has fixed', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CheckoutPanel(
            web: true,
            projects: projects,
            pick: (_) async => null,
            request: (_, _) async => jsonEncode({'error': 'managed'}),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('FACTORY_WEB_CHECKOUTS'), findsOneWidget);
    expect(find.text('Scan folders'), findsNothing);
  });
}
