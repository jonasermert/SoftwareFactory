import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/appearance/design.dart';
import 'package:factory_dashboard/dashboard.dart' show FactoryApp;
import 'package:factory_dashboard/automation/service_status.dart';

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
  testDashboard(
    'a malformed refresh preserves the last public observation and can recover',
    (t) async {
      await t.resize(390, 950);
      const first = '2026-12-19T13:00:00Z';
      const next = '2026-12-19T13:01:00+00:00';
      final requests = <String>[];
      var reply = fixture(first);
      await t.show(
        FactoryApp(
          initialUri: Uri.parse('https://factory.invalid/status'),
          appearanceStore: (read: () => 'en-light', write: (_) {}),
          transport: (path, body) async {
            requests.add(path);
            return reply;
          },
        ),
      );
      await t.pump();
      expect(see.text('60.00 %'), findsOneComponent);
      await t.tap(see.text('7 Days'));
      await t.pump();
      expect(see.text('75.00 %'), findsOneComponent);
      Future<void> refresh(String body) async {
        reply = body;
        await t.tap(see.byTooltip('Refresh status'));
        await t.pump();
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
          see.textContaining('Last known state · 2026-12-19 13:00'),
          findsOneComponent,
        );
        expect(see.text('75.00 %'), findsOneComponent);
        expect(
          t.rolesAround(see.text('Status not achievable')),
          contains('status'),
        );
      }
      await refresh(fixture(next));
      expect(
        see.textContaining('Revision · 2026-12-19 13:01'),
        findsOneComponent,
      );
      expect(see.text('75.00 %'), findsOneComponent);
      expect(requests, List.filled(8, 'status'));
      await t.show(const SizedBox());
    },
  );

  Future<void> start(
    Tester t, {
    required double width,
    required double height,
  }) async {
    await t.resize(width, height);
    await t.show(
      TestApp(
        home: ServiceStatusPage(
          request: (path, body) async {
            expect(path, 'status');
            expect(body, isEmpty);
            return fixture(at);
          },
        ),
      ),
    );
    await t.pump();
  }

  for (final dark in [false, true]) {
    testDashboard(
      'daily bars, labels and banner are green, yellow or red, dark: $dark',
      (t) async {
        await t.resize(920, 2800);
        Object? components = {'api': true, 'board': false, 'scheduler': null};
        await t.show(
          TestApp(
            home: ServiceStatusPage(
              request: (_, _) async => jsonEncode({
                ...jsonDecode(fixture('2026-12-19T13:00:00Z')) as Map,
                'components': components,
              }),
            ),
          ),
        );
        await t.pump();
        for (final (day, color) in const [
          ('2026-12-19', Color.theme('green')), // 1/1
          ('2026-12-18', gold), // 2/3
          ('2026-12-01', Color.theme('red')), // 0/1
          ('2026-12-02', Color.theme('line')), // no measurement
        ]) {
          expect(
            t.stylesOf(see.byKey(Key('api-$day')))['background-color'],
            color.css,
            reason: day,
          );
        }
        Color? text(String value) =>
            t.component<Text>(see.text(value)).style?.color;
        expect(text('Operational')?.css, const Color.theme('green').css);
        expect(text('Outage')?.css, const Color.theme('red').css);

        for (final (state, message, color) in const [
          ({'api': true, 'board': false}, 'Limitations recognised', gold),
          ({'api': true, 'board': null}, 'All tested systems work', green),
          (
            {'api': false, 'board': null},
            'All tested systems have failed',
            red,
          ),
          ({'api': null}, 'No active measurements', Color.theme('line')),
          ({'api': 'invalid'}, 'Status not achievable', red),
        ]) {
          components = state;
          await t.tap(see.byTooltip('Refresh status'));
          await t.pump();
          expect(see.text(message), findsOneComponent);
          final banner = t.component<Container>(
            see.byKey(const Key('status-banner')),
          );
          expect(banner.decoration?.color?.css, color.css);
        }
        await t.show(const SizedBox());
      },
    );
  }

  testDashboard(
    'status translates only recognised incident stages on locale changes',
    (t) async {
      await t.resize(320, 3400);
      final requests = <String>[];
      const stages = {
        'Investigation': 'Untersuchung',
        'Cause recognised': 'Ursache erkannt',
        'Observation': 'Beobachtung',
        'Fixed': 'Behoben',
        'Open':
            'Open', // Unrecognised stage, even though it is also a UI label.
      };
      await t.show(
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
      await t.pump();
      for (final language in ['DE', 'EN']) {
        await t.tap(see.text(language));
        await t.pump();
        final german = language == 'DE';
        final component = german ? 'Aufgabendatenbank' : 'Task database';
        for (final entry in stages.entries) {
          expect(
            see.text('$component · ${german ? entry.value : entry.key}'),
            findsOneComponent,
          );
        }
        expect(
          see.text('Fixed {0} · Überprüfung'),
          findsNComponents(stages.length),
        );
        expect(see.textContaining('PRIVATE'), findsNothing);
      }
      expect(requests, ['status']);
      await t.show(const SizedBox());
    },
  );

  testDashboard('320px UTC selection, weighted totals', (t) async {
    await start(t, width: 320, height: 840);
    final date = see.byKey(const Key('api-date'));
    DropdownButton<String> dropdown() => t.component(date);
    expect(dropdown().label, 'Factory API · Date');
    expect(dropdown().value, '2026-12-19');
    expect(dropdown().items, hasLength(90));
    expect(see.text('60.00 %'), findsOneComponent);
    await t.tap(see.text('7 Days'));
    await t.pump();
    expect(dropdown().items, hasLength(7));
    expect(see.text('75.00 %'), findsOneComponent);
    await t.choose(date, '2026-12-16');
    expect(dropdown().value, '2026-12-16');
    expect(
      see.descendant(
        of: see.byKey(const Key('api-strip')),
        matching: see.text('No measurement'),
      ),
      findsOneComponent,
    );
    await t.choose(date, '2026-12-18');
    at = '2026-12-20T00:00:01Z';
    await t.pump(const Duration(seconds: 61));
    await t.pump();
    expect(dropdown().value, '2026-12-18');
    await t.show(const SizedBox());
  });

  testDashboard(
    'filter ongoing incidents across UTC range and combine filters',
    (t) async {
      at = '2026-12-19T13:00:00Z';
      await start(t, width: 920, height: 2800);
      final items = see.byType(ListTile);
      expect(items, findsNComponents(3));
      await t.tap(see.text('30 Days'));
      await t.pump();
      expect(items, findsNComponents(3));
      await t.tap(see.text('7 Days'));
      await t.pump();
      expect(items, findsNComponents(2));
      await t.tap(see.text('Open only'));
      await t.pump();
      expect(items, findsOneComponent);
      expect(see.text('Task database · Open'), findsOneComponent);
      await t.choose(see.byKey(const Key('incident-component')), 'Factory API');
      await t.pump();
      expect(items, findsNothing);
      await t.tap(see.text('Open only'));
      await t.pump();
      expect(items, findsOneComponent);
      await t.show(const SizedBox());
    },
  );
}
