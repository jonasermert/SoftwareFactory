import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';
import 'package:factory_dashboard/platform/release_manager.dart';

import '../quality/preview_test.dart' show fixture;

Future<void> tap(Tester t, Finder f) async {
  await t.pump();
  await t.tap(f);
  await t.pump();
}

const repository = 'sample_apps/demoexpenses';
final plan = {
  'key': 'demoexpenses',
  'repository': repository,
  'head': 'a' * 40,
  'notes': '## Functions\n- Search',
  'fingerprint': 'binding',
  'changes': 2,
  'tag': 'v1.1.0',
  'version': '1.1.0+2',
  'suggested': '1.1.0+2',
  'base': 'v1.0.0',
  'branch': 'main',
  'targets': ['web', 'apk'],
};
final job = {
  ...plan,
  'id': 'f' * 32,
  'target': 'web',
  'state': 'ready',
  'file': 'demoexpenses-v1.1.0-web.zip',
  'size': 123,
  'sha256': 'b' * 64,
  'coverage': {'percent': 95},
  'passed': ['analyze', 'coverage', 'releaseWeb'],
  'created': '2026-12-19T10:00:00Z',
};
void main() {
  for (final width in [810.0, 1250.0]) {
    testDashboard('Release approval and digest at $width', (t) async {
      await t.resize(width, 1050);
      final calls = <Map>[];
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
          transport: (path, body) async {
            if (path == 'snapshot') return fixture(path, body);
            final data = jsonDecode(body);
            calls.add(data);
            expect(path, 'overview');
            return jsonEncode(switch (data['action']) {
              'releaseList' => {
                'tools': true,
                'projects': [
                  {'key': 'demoexpenses', 'repository': repository},
                ],
              },
              'releasePlan' => {'history': [], 'plan': plan},
              'releaseBuild' => {'job': job},
              'releasePublish' => {
                'job': {
                  ...job,
                  'state': 'published',
                  'url': 'https://github.com/$repository/releases/tag/v1.1.0',
                },
              },
              _ => throw StateError('unexpected request'),
            });
          },
        ),
      );
      await t.pump();
      await tap(t, see.text('Projects'));
      await tap(t, see.text('Releases'));
      expect(see.text('Release Manager'), findsOneComponent);
      await tap(t, see.text('Prepare build'));
      expect(calls.last['action'], 'releasePlan');
      await tap(t, see.text('Starting the build'));
      expect(calls.last['fingerprint'], 'binding');
      expect(see.text('Download build'), findsComponents);
      final publish = see.withText(FilledButton, 'Approve GitHub release');
      expect(t.component<FilledButton>(publish).onPressed, isNull);
      for (final label in [
        'Changelog and migration checked',
        'Artifact and checksum checked',
        'Release granted for this repository and this version',
      ]) {
        await tap(t, see.text(label));
      }
      expect(t.component<FilledButton>(publish).onPressed, isNotNull);
      await t.enterText(see.byType(TextField).last, 'Revised');
      await t.pump();
      expect(t.component<FilledButton>(publish).onPressed, isNull);
      for (final label in [
        'Changelog and migration checked',
        'Artifact and checksum checked',
        'Release granted for this repository and this version',
      ]) {
        await tap(t, see.text(label));
      }
      await tap(t, see.text('Approve GitHub release'));
      final field = see.descendant(
        of: see.byType(AlertDialog),
        matching: see.byType(TextField),
      );
      await t.enterText(field, 'wrong');
      await t.pump();
      expect(
        t
            .component<FilledButton>(
              see.withText(FilledButton, 'Publishing now'),
            )
            .onPressed,
        isNull,
      );
      expect(calls.last['action'], 'releaseBuild');
      await t.enterText(field, '$repository@v1.1.0');
      await t.pump();
      await tap(t, see.text('Publishing now'));
      expect(calls.last['action'], 'releasePublish');
      expect(calls.last['sha256'], job['sha256']);
      expect(calls.last['checks'], ['notes', 'artifact', 'approval']);
      expect(calls.last['notes'], 'Revised');
      expect(calls.last['confirm'], '$repository@v1.1.0');
      expect(calls.last['fingerprint'], plan['fingerprint']);
      expect(see.text('Approve GitHub release'), findsNothing);
      await t.show(const SizedBox());
    });
  }
  testDashboard('a failed plan reload retires all prior release checks', (
    t,
  ) async {
    await t.resize(800, 1150);
    final calls = <String>[];
    var current = {...job, 'target': 'apk'};
    var unavailable = false;
    await t.show(
      TestApp(
        home: ScrollArea(
          child: ReleaseManager(
            request: (_, body) async {
              final action = jsonDecode(body)['action'] as String;
              calls.add(action);
              if (action == 'releaseList') {
                return jsonEncode({
                  'tools': true,
                  'projects': [
                    {'key': 'demoexpenses', 'repository': repository},
                  ],
                });
              }
              if (unavailable) return jsonEncode({'error': 'network'});
              return jsonEncode({'history': [], 'plan': plan, 'job': current});
            },
          ),
        ),
      ),
    );
    await t.pump();
    final approve = see.withText(FilledButton, 'Approve GitHub release');
    final reload = see.byTooltip('Reload the release');
    expect(approve, findsOneComponent);
    expect(
      t
          .component<ChoiceChip>(see.withText(ChoiceChip, 'Android · APK'))
          .selected,
      isTrue,
    );
    for (final label in [
      'Changelog and migration checked',
      'Artifact and checksum checked',
      'Release granted for this repository and this version',
    ]) {
      await tap(t, see.text(label));
    }
    expect(t.component<FilledButton>(approve).onPressed, isNotNull);
    unavailable = true;
    await tap(t, reload);
    expect(approve, findsNothing);
    expect(see.textContaining('Check GitHub connection'), findsOneComponent);
    unavailable = false;
    await tap(t, reload);
    expect(t.component<FilledButton>(approve).onPressed, isNull);
    for (final mismatch in [
      {'sha256': 'truncated'},
      {'id': 'wrong'},
      {'file': ''},
      {'head': 'b' * 40},
      {'repository': 'sample_apps/another'},
      {'tag': 'v2.0.0'},
      {'fingerprint': 'different'},
      {'key': 'another'},
    ]) {
      current = {...job, ...mismatch};
      await tap(t, reload);
      expect(approve, findsNothing, reason: mismatch.toString());
      if (mismatch.keys.any(['id', 'file', 'sha256'].contains)) {
        expect(see.text('Download build'), findsNothing);
        expect(
          see.text('Artifact missing, changed or too large.'),
          findsOneComponent,
        );
      } else {
        expect(
          see.textContaining('The status of the project has changed.'),
          findsOneComponent,
        );
      }
    }
    expect(calls.skip(1), everyElement('releasePlan'));
  });
  testDashboard('Narrow view keeps history after dirty preview', (t) async {
    await t.resize(340, 780);
    await t.show(
      TestApp(
        home: ScrollArea(
          child: ReleaseManager(
            request: (_, body) async {
              if (jsonDecode(body)['action'] == 'releaseList')
                return jsonEncode({
                  'tools': true,
                  'projects': [
                    {'key': 'demoexpenses', 'repository': repository},
                  ],
                });
              return jsonEncode({
                'history': [job],
                'issue': 'dirty',
              });
            },
          ),
        ),
      ),
    );
    await t.pump();
    expect(see.textContaining('Working copy not clean'), findsOneComponent);
    await tap(t, see.text('v1.1.0 · Web · ZIP'));
    expect(see.text('Download build'), findsOneComponent);
    expect(see.text('Approve GitHub release'), findsNothing);
  });
}
