import 'dart:convert';

import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:factory_windows/dashboard/dashboard.dart' show FactoryApp;
import 'package:factory_windows/dashboard/automation/service_status.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

String fixture(String at) {
  final today = DateTime.parse(at).millisecondsSinceEpoch ~/ 1000;
  return jsonEncode({
    'at': at,
    'stored': true,
    'components': {'api': true, 'board': false, 'scheduler': null},
    'history': {
      'api': {
        '2026-12-19': [1, 1],
        '2026-12-18': [2, 3],
        '2026-12-01': [0, 1],
        '2026-01-01': [0, 1000],
      },
    },
    'incidents': [
      {'component': 'api', 'start': today - 100, 'end': today - 5},
      {'component': 'board', 'start': today - 800000, 'end': null},
      {'component': 'api', 'start': today - 900000, 'end': today - 800000},
    ],
  });
}

void main() {
  test('direct status and previous hash links are public routes', () {
    for (final path in ['/status', '/status?x=3', '/#/status']) {
      expect(isStatusEntry(Uri.parse('https://factory.invalid$path')), true);
    }
    for (final path in ['/', '/login', '/status-unsafe', '/private#/status']) {
      expect(isStatusEntry(Uri.parse('https://factory.invalid$path')), false);
    }
  });

  String at = '2026-12-19T13:00:00Z';
  testWidgets(
    'a malformed refresh preserves the last public observation and can recover',
    (t) async {
      await t.binding.setSurfaceSize(const Size(390, 950));
      addTearDown(() => t.binding.setSurfaceSize(null));
      const first = '2026-12-19T13:00:00Z';
      const next = '2026-12-19T13:01:00+00:00';
      final requests = <String>[];
      var reply = fixture(first);
      await t.pumpWidget(
        FactoryApp(
          initialUri: Uri.parse('https://factory.invalid/status'),
          appearanceStore: (read: () => 'en-light', write: (_) {}),
          transport: (path, body) async {
            requests.add(path);
            return reply;
          },
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('60.00 %'), findsOneWidget);
      await t.tap(find.text('7 Days'));
      await t.pumpAndSettle();
      expect(find.text('75.00 %'), findsOneWidget);
      Future<void> refresh(String body) async {
        reply = body;
        await t.tap(find.byTooltip('Refresh status'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      final base = jsonDecode(fixture(next)) as Map;
      for (final fields in [
        {
          'history': {
            'api': {
              '2026-12-19': [2, 1],
            },
          },
        },
        {
          'history': {
            'api': {
              '2026-12-19': [1],
            },
          },
        },
        {
          'components': {'api': 'true'},
        },
        {'at': 'invalid'},
        {
          'incidents': [
            {'component': 'api', 'start': 42, 'end': 41},
          ],
        },
        {
          'bulletins': [
            {'component': 'api', 'published': 123},
          ],
        },
      ]) {
        await refresh(jsonEncode({...base, ...fields}));
        expect(
          find.textContaining('Last known state · 2026-12-19 13:00'),
          findsOneWidget,
        );
        expect(find.text('75.00 %'), findsOneWidget);
        expect(
          t.getSemantics(find.text('Status not achievable')),
          matchesSemantics(label: 'Status not achievable', isLiveRegion: true),
        );
      }
      await refresh(fixture(next));
      expect(
        find.textContaining('Revision · 2026-12-19 13:01'),
        findsOneWidget,
      );
      expect(find.text('75.00 %'), findsOneWidget);
      expect(requests, List.filled(8, 'status'));
      await t.pumpWidget(const SizedBox());
    },
  );

  Future<void> start(WidgetTester t, Size size) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: ServiceStatusPage(
          request: (path, body) async {
            expect(path, 'status');
            expect(body, isEmpty);
            return fixture(at);
          },
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final dark in [false, true]) {
    testWidgets(
      'daily bars, labels and banner are green, yellow or red, dark: $dark',
      (t) async {
        await t.binding.setSurfaceSize(const Size(920, 2800));
        addTearDown(() => t.binding.setSurfaceSize(null));
        Object? components = {'api': true, 'board': false, 'scheduler': null};
        await t.pumpWidget(
          MaterialApp(
            theme: factoryTheme(dark: dark),
            home: ServiceStatusPage(
              request: (_, _) async => jsonEncode({
                ...jsonDecode(fixture('2026-12-19T13:00:00Z')) as Map,
                'components': components,
              }),
            ),
          ),
        );
        await t.pumpAndSettle();
        final colors = dark ? darkColors : lightColors;
        Color? fill(Finder finder) =>
            (t.widget<Container>(finder).decoration as BoxDecoration).color;
        for (final (day, color) in [
          ('2026-12-19', colors.green), // 1/1
          ('2026-12-18', gold), // 2/3
          ('2026-12-01', colors.red), // 0/1
          ('2026-12-02', colors.line), // no measurement
        ]) {
          final bar = find.descendant(
            of: find.byKey(Key('api-$day')),
            matching: find.byType(Container),
          );
          expect(fill(bar), color, reason: day);
        }
        Color? text(String value) =>
            t.widget<Text>(find.text(value)).style?.color;
        expect(text('Operational'), colors.green);
        expect(text('Outage'), colors.red);

        for (final (state, message, color) in [
          ({'api': true, 'board': false}, 'Limitations recognised', gold),
          ({'api': true, 'board': null}, 'All tested systems work', green),
          (
            {'api': false, 'board': null},
            'All tested systems have failed',
            red,
          ),
          ({'api': null}, 'No active measurements', colors.line),
          ({'api': 'invalid'}, 'Status not achievable', red),
        ]) {
          components = state;
          await t.tap(find.byTooltip('Refresh status'));
          await t.pumpAndSettle();
          expect(find.text(message), findsOneWidget);
          expect(fill(find.byKey(const Key('status-banner'))), color);
        }
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'status translates only recognised incident stages on locale changes',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 3400));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final requests = <String>[];
      const stages = {
        'Investigation': 'Untersuchung',
        'Cause recognised': 'Ursache erkannt',
        'Observation': 'Beobachtung',
        'Fixed': 'Behoben',
        'Open':
            'Open', // Unrecognised stage, even though it is also a UI label.
      };
      await t.pumpWidget(
        FactoryApp(
          initialUri: Uri.parse('https://factory.invalid/#/status'),
          appearanceStore: (read: () => 'en-light', write: (_) {}),
          transport: (path, body) async {
            requests.add(path);
            final data = jsonDecode(fixture('2026-12-19T13:00:00Z'));
            data['incidents'] = [];
            data['bulletins'] = [
              for (final stage in stages.keys)
                {
                  'component': 'board',
                  'stage': stage,
                  'published': 'Fixed {0} · Überprüfung',
                  'notes': 'PRIVATE',
                },
            ];
            return jsonEncode(data);
          },
        ),
      );
      await t.pumpAndSettle();
      for (final language in ['DE', 'EN']) {
        await t.tap(find.byKey(ValueKey('language-$language')));
        await t.pumpAndSettle();
        final german = language == 'DE';
        final component = german ? 'Aufgabendatenbank' : 'Task database';
        for (final entry in stages.entries) {
          expect(
            find.text('$component · ${german ? entry.value : entry.key}'),
            findsOneWidget,
          );
        }
        expect(
          find.text('Fixed {0} · Überprüfung'),
          findsNWidgets(stages.length),
        );
        expect(find.textContaining('PRIVATE'), findsNothing);
        expect(t.takeException(), isNull);
      }
      expect(requests, ['status']);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('320px UTC selection, weighted totals and keyboard navigation', (
    t,
  ) async {
    await start(t, const Size(320, 840));
    final date = find.byKey(const Key('api-date'));
    DropdownButton<String> dropdown() => t.widget(date);
    final label = t.getSemantics(date).label;
    expect(label, contains('Factory API · Date'));
    expect(label, contains('2026-12-19'));
    expect(label, isNot(contains('Operational')));
    expect(label, isNot(contains('60.00 %')));
    expect(dropdown().items, hasLength(90));
    expect(find.text('60.00 %'), findsOneWidget);
    await t.tap(find.text('7 Days'));
    await t.pumpAndSettle();
    expect(dropdown().items, hasLength(7));
    expect(find.text('75.00 %'), findsOneWidget);
    final strip = t
        .widget<Focus>(find.byKey(const Key('api-focus')))
        .focusNode!;
    strip.requestFocus();
    await t.pump();
    for (final (key, day) in [
      (LogicalKeyboardKey.arrowLeft, '18'),
      (LogicalKeyboardKey.home, '13'),
      (LogicalKeyboardKey.arrowLeft, '13'),
      (LogicalKeyboardKey.arrowRight, '14'),
      (LogicalKeyboardKey.end, '19'),
    ]) {
      await t.sendKeyEvent(key);
      await t.pumpAndSettle();
      expect(dropdown().value, '2026-12-$day');
      expect(strip.hasFocus, true);
      if (day == '18') expect(find.text('2/3 successful'), findsOneWidget);
    }
    await t.tap(date);
    await t.pumpAndSettle();
    await t.tap(find.text('2026-12-16').last);
    await t.pumpAndSettle();
    expect(dropdown().value, '2026-12-16');
    expect(
      find.descendant(
        of: find.byKey(const Key('api-strip')),
        matching: find.text('No measurement'),
      ),
      findsOneWidget,
    );
    await t.tap(find.byKey(const Key('api-2026-12-18')));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
    expect(
      t.widget<Focus>(find.byKey(const Key('board-focus'))).focusNode!.hasFocus,
      true,
    );
    at = '2026-12-20T00:00:01Z';
    await t.pump(const Duration(seconds: 61));
    await t.pumpAndSettle();
    expect(dropdown().value, '2026-12-18');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('filter ongoing incidents across UTC range and combine filters', (
    t,
  ) async {
    at = '2026-12-19T13:00:00Z';
    await start(t, const Size(920, 2800));
    final items = find.byType(ListTile);
    expect(items, findsNWidgets(3));
    await t.tap(find.text('30 Days'));
    await t.pumpAndSettle();
    expect(items, findsNWidgets(3));
    await t.tap(find.text('7 Days'));
    await t.pumpAndSettle();
    expect(items, findsNWidgets(2));
    await t.tap(find.text('Open only'));
    await t.pumpAndSettle();
    expect(items, findsOneWidget);
    expect(find.text('Task database · Open'), findsOneWidget);
    await t.tap(find.byKey(const Key('incident-component')));
    await t.pumpAndSettle();
    await t.tap(find.text('Factory API').last);
    await t.pumpAndSettle();
    expect(items, findsNothing);
    await t.tap(find.text('Open only'));
    await t.pumpAndSettle();
    expect(items, findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
