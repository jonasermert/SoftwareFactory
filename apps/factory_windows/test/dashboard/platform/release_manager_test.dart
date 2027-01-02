import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/platform/release_manager.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/preview_test.dart' show fixture;

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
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
  final previews = kIsWeb ? null : Platform.environment['FACTORY_PREVIEWS'];
  setUpAll(() async {
    if (previews == null) return;
    for (final (family, path) in [
      ('Geist', 'assets/fonts/Geist.ttf'),
      ('GeistMono', 'assets/fonts/GeistMono.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });
  for (final desktop in [false, true]) {
    testWidgets('Release approval and digest desktop=$desktop', (t) async {
      await t.binding.setSurfaceSize(Size(desktop ? 1250 : 810, 1050));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final calls = <Map>[], view = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: view,
          child: FactoryApp(
            desktopSetup: desktop,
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
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('Projects'));
      await tap(t, find.text('Releases'));
      expect(find.text('Release Manager'), findsOneWidget);
      await tap(t, find.text('Prepare build'));
      expect(calls.last['action'], 'releasePlan');
      await tap(t, find.text('Starting the build'));
      expect(calls.last['fingerprint'], 'binding');
      expect(
        find.text('Download build'),
        desktop ? findsNothing : findsWidgets,
      );
      final publish = find.widgetWithText(
        FilledButton,
        'Approve GitHub release',
      );
      expect(t.widget<FilledButton>(publish).onPressed, isNull);
      for (final label in [
        'Changelog and migration checked',
        'Artifact and checksum checked',
        'Release granted for this repository and this version',
      ]) {
        await tap(t, find.text(label));
      }
      expect(t.widget<FilledButton>(publish).onPressed, isNotNull);
      if (desktop && previews != null) {
        await t.runAsync(() async {
          final boundary =
              view.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$previews/release-manager.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await t.enterText(find.byType(TextField).last, 'Revised');
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(publish).onPressed, isNull);
      for (final label in [
        'Changelog and migration checked',
        'Artifact and checksum checked',
        'Release granted for this repository and this version',
      ]) {
        await tap(t, find.text(label));
      }
      await tap(t, find.text('Approve GitHub release'));
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await t.enterText(field, 'wrong');
      await t.pump();
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Publishing now'),
            )
            .onPressed,
        isNull,
      );
      expect(calls.last['action'], 'releaseBuild');
      await t.enterText(field, '$repository@v1.1.0');
      await t.pumpAndSettle();
      await tap(t, find.text('Publishing now'));
      expect(calls.last['action'], 'releasePublish');
      expect(calls.last['sha256'], job['sha256']);
      expect(calls.last['checks'], ['notes', 'artifact', 'approval']);
      expect(calls.last['notes'], 'Revised');
      expect(calls.last['confirm'], '$repository@v1.1.0');
      expect(calls.last['fingerprint'], plan['fingerprint']);
      expect(find.text('Approve GitHub release'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets('a failed plan reload retires all prior release checks', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(800, 1150));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final calls = <String>[];
    var current = {...job, 'target': 'apk'};
    var unavailable = false;
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReleaseManager(
              desktop: false,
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
                return jsonEncode({
                  'history': [],
                  'plan': plan,
                  'job': current,
                });
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final approve = find.widgetWithText(FilledButton, 'Approve GitHub release');
    final reload = find.byTooltip('Reload the release');
    expect(approve, findsOneWidget);
    expect(
      t
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Android · APK'))
          .selected,
      isTrue,
    );
    for (final label in [
      'Changelog and migration checked',
      'Artifact and checksum checked',
      'Release granted for this repository and this version',
    ]) {
      await tap(t, find.text(label));
    }
    expect(t.widget<FilledButton>(approve).onPressed, isNotNull);
    unavailable = true;
    await tap(t, reload);
    expect(approve, findsNothing);
    expect(find.textContaining('Check GitHub connection'), findsOneWidget);
    unavailable = false;
    await tap(t, reload);
    expect(t.widget<FilledButton>(approve).onPressed, isNull);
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
        expect(find.text('Download build'), findsNothing);
        expect(
          find.text('Artifact missing, changed or too large.'),
          findsOneWidget,
        );
      } else {
        expect(
          find.textContaining('The status of the project has changed.'),
          findsOneWidget,
        );
      }
    }
    expect(calls.skip(1), everyElement('releasePlan'));
  });
  testWidgets('Narrow view keeps history after dirty preview', (t) async {
    await t.binding.setSurfaceSize(const Size(340, 780));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReleaseManager(
              desktop: false,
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
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Working copy not clean'), findsOneWidget);
    await tap(t, find.text('v1.1.0 · Web · ZIP'));
    expect(find.text('Download build'), findsOneWidget);
    expect(find.text('Approve GitHub release'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
