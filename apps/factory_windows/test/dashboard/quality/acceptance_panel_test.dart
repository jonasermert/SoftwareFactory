import 'dart:convert';
import 'dart:io';

import 'package:factory_windows/dashboard/quality/acceptance_panel.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void _desktopImport() {
  testWidgets(
    'Desktop imports a report, shows stale SHA and preserves it on invalid replacement',
    (t) async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/acceptance.json');
      final report = {
        'schema': 'softwarefactory.web-acceptance.v2',
        'commit': 'a' * 40,
        'host': 'Linux x86_64',
        'clean': true,
        'createdAt': '2026-12-19T13:00:00Z',
        'tools': {'docker': null},
        'checks': {
          for (final key in [
            'build',
            'http',
            'chromium',
            'firefox',
            'webkit',
            'amd64',
            'arm64',
          ])
            key: {
              'status': key == 'arm64' ? 'missing' : 'passed',
              'reason': 'Test',
              'seconds': 1,
            },
        },
      };
      file.writeAsStringSync(jsonEncode(report));
      var uploads = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: factoryTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: AcceptancePanel(
                pick: () async => file.path,
                request: (route, body) async {
                  expect(route, 'overview');
                  final args = jsonDecode(body);
                  if (args['action'] == 'acceptance') return '{}';
                  expect(args['action'], 'importAcceptance');
                  expect(args['report'], report);
                  uploads++;
                  return jsonEncode({
                    'current': 'b' * 40,
                    'report': report,
                    'match': 'stale',
                    'accepted': false,
                  });
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('dart run tools/web/web_acceptance.dart'),
        findsOneWidget,
      );
      Future<void> upload() async {
        await t.runAsync(() async {
          await t.tap(find.text('Import report'));
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
        await t.pumpAndSettle();
      }

      await upload();
      expect(uploads, 1);
      expect(find.text('Stale'), findsOneWidget);
      expect(find.textContaining('ARM64 · Missing'), findsOneWidget);
      file.writeAsStringSync('x' * 32769);
      await upload();
      expect(uploads, 1);
      expect(find.textContaining('Import failed'), findsOneWidget);
      expect(find.text('Stale'), findsOneWidget);
    },
  );
}

void main() {
  if (!kIsWeb) _desktopImport();
  testWidgets(
    'browser selection enforces byte limit, UTF-8, cancellation and schema handoff',
    (t) async {
      List<int>? incoming;
      final uploads = <Map>[];
      await t.pumpWidget(
        MaterialApp(
          theme: factoryTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: AcceptancePanel(
                readBytes: () async => incoming,
                request: (route, body) async {
                  expect(route, 'overview');
                  final args = jsonDecode(body);
                  if (args['action'] == 'importAcceptance')
                    uploads.add(args['report']);
                  return '{}';
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> upload(List<int>? bytes) async {
        incoming = bytes;
        await t.tap(find.text('Import report'));
        await t.pumpAndSettle();
      }

      await upload(null);
      expect(find.textContaining('Import failed'), findsNothing);
      for (final bytes in [
        utf8.encode('{'),
        utf8.encode('{"x":"${'ä' * 16381}"}'),
        [0xff, 0xff],
      ]) {
        await upload(bytes);
        expect(find.textContaining('Import failed'), findsOneWidget);
      }
      expect(uploads, isEmpty);
      final data = {
        'schema': 'softwarefactory.platform.v1',
        'target': 'web-amd64',
      };
      await upload(utf8.encode(jsonEncode(data).padRight(32768)));
      expect(uploads, [data]);
    },
  );

  testWidgets('acceptance stays readable without a file picker', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: factoryTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AcceptancePanel(request: (route, body) async => '{}'),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Import report'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('No report imported yet.'), findsOneWidget);
  });
}
