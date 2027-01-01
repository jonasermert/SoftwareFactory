import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/projects/project_overview.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  for (final desktop in [false, true]) {
    testWidgets(
      'project overview and actions on ${desktop ? "Windows" : "web"}',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(1360, 1120);
        addTearDown(t.view.reset);
        final out = kIsWeb ? null : Platform.environment['FACTORY_PREVIEWS'];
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
        await t.pumpWidget(
          RepaintBoundary(
            key: key,
            child: FactoryApp(
              desktopSetup: desktop,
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
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Projects'));
        await t.pumpAndSettle();
        await t.tap(find.text('Project overview'));
        await t.pumpAndSettle();
        expect(find.text('demomeals'), findsOneWidget);
        expect(find.textContaining('Last known state'), findsOneWidget);
        expect(
          find.textContaining('Dashboard machine'),
          desktop ? findsNothing : findsOneWidget,
        );
        if (out != null)
          await t.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File('$out/${desktop ? "windows" : "web"}-overview.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        await t.tap(find.text('Test errors · 1'));
        await t.pumpAndSettle();
        expect(find.text('Library'), findsNothing);
        await t.tap(find.text('Cursor'));
        await t.pumpAndSettle();
        expect(calls.last['editor'], 'Cursor.exe');
        expect(calls.last['key'], 'demomeals');
        await t.tap(find.text('Flutter tests'));
        await t.pumpAndSettle();
        expect(calls.last['action'], 'status');
        expect(find.text('flutter analyze'), findsOneWidget);
        await t.tap(find.byTooltip('Close'));
        await t.pumpAndSettle();
        await t.tap(
          find.descendant(
            of: find.byType(ProjectOverview),
            matching: find.text('Tasks'),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Project overview'), findsNothing);
      },
    );
  }
  testWidgets(
    'narrow read-only view drops unassigned data and filters by name',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 820);
      addTearDown(t.view.reset);
      final row = project('Library')..remove('local');
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProjectOverview(
                admin: false,
                desktop: false,
                projects: [row],
                navigate: (_, __) {},
                request: (_, __) async => jsonEncode({
                  'rows': [row, project('Hidden')],
                  'tools': true,
                }),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Hidden'), findsNothing);
      expect(find.text('Cursor'), findsNothing);
      expect(find.text('Flutter tests'), findsNothing);
      await t.enterText(find.byType(TextField), 'xxx');
      await t.pumpAndSettle();
      expect(find.textContaining('No suitable'), findsOneWidget);
    },
  );
}
