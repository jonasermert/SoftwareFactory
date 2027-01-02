import 'dart:convert';

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/setup/setup_guide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/preview_test.dart' show fixture;

void main() {
  Future<List<String>> show(
    WidgetTester t,
    Map<String, dynamic> guide, {
    String firstRun = 'task',
    bool hasProjects = true,
    bool syncing = false,
    bool connect = true,
  }) async {
    final calls = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SetupGuidePanel(
              guide: guide,
              user: 'mira',
              firstRun: firstRun,
              name: 'demomeals',
              hasProjects: hasProjects,
              syncing: syncing,
              onConnect: connect ? () => calls.add('connect') : null,
              onSync: () => calls.add('sync'),
              onChecks: () => calls.add('checks'),
              onTasks: () => calls.add('tasks'),
              onSetup: () => calls.add('setup'),
              onHide: () => calls.add('hide'),
            ),
          ),
        ),
      ),
    );
    return calls;
  }

  Finder step(int n) => find.text('STEP $n OF 5');
  final linked = {
    'project': 'demomeals',
    'directory': '/home/you/demomeals',
    'tools': true,
    'packages': true,
    'running': false,
  };

  testWidgets('each state offers exactly the next action', (t) async {
    final empty = {'project': null, 'tools': false, 'running': false};
    var calls = await show(t, empty);
    expect(step(2), findsOneWidget);
    expect(find.text('Signed in as mira'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    await t.tap(find.text('Connect project'));
    expect(calls, ['connect']);

    await show(t, empty, connect: false);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.textContaining('Scan folders'), findsOneWidget);

    await show(t, empty, hasProjects: false, syncing: true);
    expect(find.text('Your GitHub projects are being loaded.'), findsOneWidget);
    calls = await show(t, empty, hasProjects: false);
    await t.tap(find.text('Open GitHub Sync'));
    expect(calls, ['sync']);

    await show(t, {...linked, 'tools': false, 'command': 'restart me'});
    expect(step(3), findsOneWidget);
    expect(find.text('restart me'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);

    await show(t, {...linked, 'packages': false});
    expect(find.text('flutter pub get'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    calls = await show(t, {...linked, 'directory': null});
    await t.tap(find.text('Open Checkouts'));
    expect(calls, ['connect']);

    calls = await show(t, linked);
    await t.tap(find.text('Open checks'));
    expect(calls, ['checks']);
    await show(t, {...linked, 'running': true});
    expect(find.text('Show check'), findsOneWidget);
  });

  testWidgets('a Docker image without Flutter goes on to the order', (t) async {
    final docker = {
      ...linked,
      'tools': false,
      'packages': false,
      'container': true,
      'flutter': false,
    };
    final calls = await show(t, docker);
    expect(find.text('STEP 3 OF 3'), findsOneWidget);
    expect(find.text('Run the first check'), findsNothing);
    expect(find.textContaining('has no Flutter'), findsOneWidget);
    await t.tap(find.text('Create task'));
    expect(calls, ['tasks']);
    await show(t, docker, firstRun: 'order');
    expect(find.text('Open tasks'), findsOneWidget);
    await show(t, {...docker, 'project': null});
    expect(find.text('STEP 2 OF 3'), findsOneWidget);

    // A custom image with Flutter still needs the permission.
    await show(t, {...linked, 'tools': false, 'container': true});
    expect(step(3), findsOneWidget);
    expect(find.textContaining('Compose file'), findsOneWidget);

    // With the Flutter container the packages are installed there.
    const install =
        'docker exec -w /projects/app stack-flutter-1 flutter pub get';
    await show(t, {
      ...linked,
      'container': true,
      'packages': false,
      'install': install,
    });
    expect(find.text(install), findsOneWidget);
    expect(find.textContaining('computer with Docker'), findsOneWidget);
  });

  testWidgets('results are explained before the first order', (t) async {
    Map<String, dynamic> result(String status, bool complete) => {
      ...linked,
      'check': {'mode': 'analyze', 'status': status, 'complete': complete},
    };
    await show(t, result('failed', false));
    expect(step(3), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);

    await show(t, result('failed', true));
    expect(step(4), findsOneWidget);
    expect(find.textContaining('That is normal'), findsOneWidget);
    expect(find.text('Create task'), findsNothing);

    var calls = await show(t, result('passed', true));
    await t.tap(find.text('Create task'));
    expect(calls, ['tasks']);

    calls = await show(t, result('passed', true), firstRun: 'order');
    expect(step(5), findsOneWidget);
    await t.tap(find.text('Open tasks'));
    await t.tap(find.text('Hide guide'));
    expect(calls, ['tasks', 'hide']);
  });

  testWidgets('the dashboard shows and hides the guide', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final width in [360.0, 1360.0]) {
      t.view.physicalSize = Size(width, 1800);
      var hidden = false;
      final data = jsonDecode(await fixture('snapshot', ''));
      data['user']['role'] = 'admin';
      data['firstRun'] = 'task';
      final guide = {'project': null, 'tools': false, 'running': false};
      await t.pumpWidget(
        FactoryApp(
          key: ValueKey(width),
          transport: (path, body) async {
            if (path == 'overview') {
              final payload = jsonDecode(body) as Map;
              if (payload['action'] != 'guide')
                return jsonEncode({'error': 'unavailable'});
              hidden = payload['hidden'];
              return jsonEncode({'hidden': hidden});
            }
            if (path == 'checkouts')
              return jsonEncode({
                'running': false,
                'count': 0,
                'links': {},
                'rows': [],
                'tools': false,
              });
            return jsonEncode({
              ...data,
              if (hidden) 'guideHidden': true else 'guide': guide,
            });
          },
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Set up Software Factory'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Connect project'));
      await t.pumpAndSettle();
      expect(find.text('Set up Software Factory'), findsOneWidget);
      expect(find.text('Clone project'), findsOneWidget);
      await t.tap(find.text('Hide guide'));
      await t.pumpAndSettle();
      expect(find.text('Set up Software Factory'), findsNothing);
    }
  });
}
