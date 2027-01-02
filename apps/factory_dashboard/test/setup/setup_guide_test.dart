import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';
import 'package:factory_dashboard/setup/setup_guide.dart';

import '../quality/preview_test.dart' show fixture;

void main() {
  Future<List<String>> show(
    Tester t,
    Map<String, dynamic> guide, {
    String firstRun = 'task',
    bool hasProjects = true,
    bool syncing = false,
    bool connect = true,
  }) async {
    final calls = <String>[];
    await t.show(
      TestApp(
        home: ScrollArea(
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
    );
    return calls;
  }

  Finder step(int n) => see.text('STEP $n OF 5');
  final linked = {
    'project': 'demomeals',
    'directory': '/home/you/demomeals',
    'tools': true,
    'packages': true,
    'running': false,
  };

  testDashboard('each state offers exactly the next action', (t) async {
    final empty = {'project': null, 'tools': false, 'running': false};
    var calls = await show(t, empty);
    expect(step(2), findsOneComponent);
    expect(see.text('Signed in as mira'), findsOneComponent);
    expect(see.byType(FilledButton), findsOneComponent);
    await t.tap(see.text('Connect project'));
    expect(calls, ['connect']);

    await show(t, empty, connect: false);
    expect(see.byType(FilledButton), findsNothing);
    expect(see.textContaining('Scan folders'), findsOneComponent);

    await show(t, empty, hasProjects: false, syncing: true);
    expect(
      see.text('Your GitHub projects are being loaded.'),
      findsOneComponent,
    );
    calls = await show(t, empty, hasProjects: false);
    await t.tap(see.text('Open GitHub Sync'));
    expect(calls, ['sync']);

    await show(t, {...linked, 'tools': false, 'command': 'restart me'});
    expect(step(3), findsOneComponent);
    expect(see.text('restart me'), findsOneComponent);
    expect(see.byType(FilledButton), findsNothing);

    await show(t, {...linked, 'packages': false});
    expect(see.text('flutter pub get'), findsOneComponent);
    expect(see.byType(FilledButton), findsNothing);
    calls = await show(t, {...linked, 'directory': null});
    await t.tap(see.text('Open Checkouts'));
    expect(calls, ['connect']);

    calls = await show(t, linked);
    await t.tap(see.text('Open checks'));
    expect(calls, ['checks']);
    await show(t, {...linked, 'running': true});
    expect(see.text('Show check'), findsOneComponent);
  });

  testDashboard('a Docker image without Flutter goes on to the order', (
    t,
  ) async {
    final docker = {
      ...linked,
      'tools': false,
      'packages': false,
      'container': true,
      'flutter': false,
    };
    final calls = await show(t, docker);
    expect(see.text('STEP 3 OF 3'), findsOneComponent);
    expect(see.text('Run the first check'), findsNothing);
    expect(see.textContaining('has no Flutter'), findsOneComponent);
    await t.tap(see.text('Create task'));
    expect(calls, ['tasks']);
    await show(t, docker, firstRun: 'order');
    expect(see.text('Open tasks'), findsOneComponent);
    await show(t, {...docker, 'project': null});
    expect(see.text('STEP 2 OF 3'), findsOneComponent);

    // A custom image with Flutter still needs the permission.
    await show(t, {...linked, 'tools': false, 'container': true});
    expect(step(3), findsOneComponent);
    expect(see.textContaining('Compose file'), findsOneComponent);

    // With the Flutter container the packages are installed there.
    const install =
        'docker exec -w /projects/app stack-flutter-1 flutter pub get';
    await show(t, {
      ...linked,
      'container': true,
      'packages': false,
      'install': install,
    });
    expect(see.text(install), findsOneComponent);
    expect(see.textContaining('computer with Docker'), findsOneComponent);
  });

  testDashboard('results are explained before the first order', (t) async {
    Map<String, dynamic> result(String status, bool complete) => {
      ...linked,
      'check': {'mode': 'analyze', 'status': status, 'complete': complete},
    };
    await show(t, result('failed', false));
    expect(step(3), findsOneComponent);
    expect(see.text('Check again'), findsOneComponent);

    await show(t, result('failed', true));
    expect(step(4), findsOneComponent);
    expect(see.textContaining('That is normal'), findsOneComponent);
    expect(see.text('Create task'), findsNothing);

    var calls = await show(t, result('passed', true));
    await t.tap(see.text('Create task'));
    expect(calls, ['tasks']);

    calls = await show(t, result('passed', true), firstRun: 'order');
    expect(step(5), findsOneComponent);
    await t.tap(see.text('Open tasks'));
    await t.tap(see.text('Hide guide'));
    expect(calls, ['tasks', 'hide']);
  });

  testDashboard('the dashboard shows and hides the guide', (t) async {
    for (final width in [360.0, 1360.0]) {
      await t.resize(width, 1800);
      var hidden = false;
      final data = jsonDecode(await fixture('snapshot', ''));
      data['user']['role'] = 'admin';
      data['firstRun'] = 'task';
      final guide = {'project': null, 'tools': false, 'running': false};
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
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
      await t.pump();
      expect(see.text('Set up Software Factory'), findsOneComponent);
      await t.tap(see.text('Connect project'));
      await t.pump();
      expect(see.text('Set up Software Factory'), findsOneComponent);
      expect(see.text('Clone project'), findsOneComponent);
      await t.tap(see.text('Hide guide'));
      await t.pump();
      expect(see.text('Set up Software Factory'), findsNothing);
    }
  });
}
