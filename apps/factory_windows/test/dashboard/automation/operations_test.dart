import 'dart:convert';

import 'package:factory_dashboard/platform/export_name.dart';
import 'package:factory_windows/dashboard/automation/operations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'a narrow area search stays local until a visible area is chosen',
    (t) async {
      final semantics = t.ensureSemantics();
      await t.binding.setSurfaceSize(const Size(390, 850));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final calls = <Map>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Operations(
              initial: 'demo',
              request: (_, raw) async {
                final args = jsonDecode(raw) as Map;
                calls.add(args);
                return jsonEncode({
                  'project': 'demo',
                  'projects': ['demo'],
                  'sections': {
                    'queue': 'Queue',
                    for (var i = 1; i <= 100; i++) 'group$i': 'Group $i',
                    'phase_review': 'Evidence 208–500',
                  },
                  'cards': [
                    {
                      'title': args['page'] == 'queue'
                          ? 'Queue item'
                          : 'No automatic release',
                      'lines': [],
                      'actions': [],
                    },
                  ],
                });
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder item) async {
        await t.ensureVisible(item);
        await t.tap(item);
        await t.pumpAndSettle();
      }

      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      final search = find.byTooltip('Find area');
      await t.enterText(field('Filtering entries'), 'item');
      await tap(search);
      await t.enterText(field('Find area'), 'stable_gate');
      await t.pumpAndSettle();
      expect(find.text('No hits'), findsOneWidget);
      await tap(find.text('Cancel'));
      expect(find.text('item'), findsOneWidget);
      expect(find.text('Queue item'), findsOneWidget);
      await tap(search);
      await t.enterText(field('Find area'), 'GROUP');
      await t.pumpAndSettle();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('Group 1'), findsOneWidget);
      expect(calls, hasLength(1));
      await t.enterText(field('Find area'), ' PhAsE_ReVieW ');
      await t.pumpAndSettle();
      expect(find.text('Evidence 208–500'), findsOneWidget);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(calls, hasLength(2));
      expect(calls.last, {
        'action': 'operations',
        'page': 'phase_review',
        'cursor': 0,
        'project': 'demo',
      });
      expect(find.text('No automatic release'), findsOneWidget);
      expect(t.getSemantics(find.text('No automatic release')).headingLevel, 3);
      semantics.dispose();
      expect(find.text('item'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  test('only known exports and numeric order versions have filenames', () {
    expect(exportName('json'), 'factory-analytics.json');
    expect(exportName('csv'), 'factory-analytics.csv');
    expect(exportName('knowledge'), 'factory-context.json');
    expect(exportName('setup'), 'factory-setup.json');
    expect(exportName('md'), 'factory-review.md');
    expect(exportName('order-42-v3'), 'factory-order-42-v3.json');
    for (final name in [
      '../report',
      'report.csv',
      'order-0-v2',
      'order-4-v0',
      'order-1-v2/other',
      'order-1-v2\n',
      'report-md.exe',
      '',
    ]) {
      expect(exportName(name), isNull);
    }
  });

  testWidgets('operations exports remain distinct from analysis and review', (
    t,
  ) async {
    final saved = <(String?, String)>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Operations(
            initial: 'demo',
            request: (_, __) async => jsonEncode({
              'project': 'demo',
              'cards': [
                for (final md in [false, true])
                  {
                    'title': md ? 'Review' : 'Run',
                    'lines': [],
                    'actions': [],
                    if (md) 'format': 'md',
                    'export': md ? '# Check\n' : '{"run":1}',
                  },
              ],
            }),
            save: (format, content) => saved.add((exportName(format), content)),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final buttons = find.text('Export report');
    expect(buttons, findsNWidgets(2));
    for (final button in [buttons.first, buttons.last]) {
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
    }
    expect(saved, [
      ('factory-report.json', '{"run":1}'),
      ('factory-report.md', '# Check\n'),
    ]);
  });

  testWidgets(
    'timeline merges steps of one run, filters and recovers in the selected project',
    (t) async {
      await t.binding.setSurfaceSize(const Size(390, 850));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final calls = <Map>[];
      var failure = '';
      Map event(String step, int at, {bool done = false}) => {
        'title': 'qa · $step',
        'lines': [done ? 'Passed' : 'Running'],
        'eventKey': 'job:qa:$step',
        'finished': done,
        'at': at,
        'actions': [
          {
            'op': 'report',
            'label': 'Open test report',
            'ref': 'job',
            'fields': {},
          },
        ],
      };
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Operations(
              initial: 'first',
              request: (_, body) async {
                final args = jsonDecode(body) as Map;
                calls.add(args);
                if (failure == 'offline') throw StateError('offline');
                final timeline = args['page'] == 'timeline';
                return jsonEncode({
                  'project': failure == 'scope' ? 'first' : args['project'],
                  'projects': ['first', 'second'],
                  'sections': {'queue': 'Queue', 'timeline': 'Timeline'},
                  'cursor': failure == 'cursor'
                      ? 1
                      : args['cursor'] == 0
                      ? 2
                      : 3,
                  'cards': [
                    if (timeline && args['cursor'] == 0) ...[
                      event('commit', 1, done: true),
                      event('tree', 2),
                    ] else if (timeline) ...[
                      event('commit', 1),
                      event('tree', 2, done: true),
                    ],
                    if (args['op'] == 'report')
                      {
                        'title': 'Check report · job',
                        'lines': [],
                        'actions': [],
                        'export': '{}',
                      },
                  ],
                });
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final item = find.text(label).last;
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap('first');
      await tap('second');
      await tap('Queue');
      await tap('Timeline');
      expect(find.text('Open test report'), findsNWidgets(2));
      expect(find.text('Running'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Tree');
      await t.pumpAndSettle();
      await tap('Update status');
      expect(calls.last['cursor'], 2);
      expect(find.text('Tree'), findsOneWidget);
      expect(find.text('qa · commit'), findsNothing);
      expect(find.text('Passed'), findsOneWidget);
      await tap('Open test report');
      expect(calls.last['ref'], 'job');
      expect(calls.last['cursor'], 3);
      expect(find.text('Check report · job'), findsOneWidget);
      expect(find.text('Passed'), findsNWidgets(2));
      for (final broken in ['offline', 'scope', 'cursor']) {
        failure = broken;
        await tap('Update status');
        expect(find.text('Please reload.'), findsOneWidget);
        expect(find.text('Open test report'), findsNothing);
        expect(find.text('Export report'), findsNothing);
        failure = '';
        await tap('Update status');
        expect(calls.last['page'], 'timeline');
        expect(calls.last['cursor'], 0);
        expect(calls.last['project'], 'second');
        expect(find.text('Open test report'), findsNWidgets(2));
        expect(find.text('Please reload.'), findsNothing);
      }
      expect(calls.where((c) => c['op'] != null), hasLength(1));
    },
  );
  testWidgets('Queue actions use the selected project and stable id', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(380, 840));
    addTearDown(() => t.binding.setSurfaceSize(null));
    Map? sent;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Operations(
            initial: 'demo',
            request: (route, body) async {
              sent = jsonDecode(body);
              return jsonEncode({
                'project': 'demo',
                'projects': ['demo'],
                'sections': {'queue': 'Queue'},
                'cards': [
                  {
                    'title': sent?['op'] == 'start' ? 'Running' : 'Waiting',
                    'lines': ['abc'],
                    'actions': [
                      {
                        'op': 'start',
                        'label': 'Start',
                        'ref': 'id1',
                        'fields': {},
                      },
                    ],
                  },
                ],
              });
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Start'));
    await t.tap(find.text('Start'));
    await t.pumpAndSettle();
    expect(sent?['ref'], 'id1');
    expect(sent?['project'], 'demo');
    expect(find.text('Running'), findsOneWidget);
  });
  testWidgets(
    'Narrow operations preserve project, validate limits and recover after errors',
    (t) async {
      await t.binding.setSurfaceSize(const Size(390, 850));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final calls = <Map>[];
      var interrupt = false;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Operations(
              initial: 'demo',
              request: (route, raw) async {
                expect(route, 'overview');
                final args = jsonDecode(raw) as Map;
                expect(args['action'], 'operations');
                expect(args['project'], 'demo');
                calls.add(args);
                if (interrupt) throw StateError('offline');
                return jsonEncode({
                  'project': 'demo',
                  'projects': ['demo'],
                  'sections': {
                    'queue': 'Queue',
                    'budgets': 'Budgets',
                    'phase_review': 'Evidence',
                  },
                  'experiments': ['phase_review'],
                  'cards': [
                    if (args['page'] == 'budgets')
                      {
                        'title': 'Change project limit',
                        'lines': [if (args['op'] == 'limit') '75 s · 100 Cent'],
                        'actions': [
                          {
                            'op': 'limit',
                            'label': 'Save limit',
                            'ref': '',
                            'fields': {
                              'Currency': ['EUR', 'USD'],
                              'Seconds': '3600',
                              'Cent': '1000',
                              'Warning off %': '80',
                            },
                          },
                        ],
                      },
                    if (args['page'] == 'phase_review')
                      for (final title in [
                        'Web acceptance',
                        '491–500 · Total and reference projects',
                      ])
                        {
                          'title': title,
                          'lines': ['No automatic release'],
                          'actions': [],
                        },
                  ],
                });
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final f = find.text(label).last;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap('Queue');
      await tap('Budgets');
      final save = find.widgetWithText(OutlinedButton, 'Save limit');
      expect(t.widget<OutlinedButton>(save).onPressed, isNull);
      await tap('Currency');
      await tap('USD');
      const values = {'Seconds': '75', 'Cent': '100', 'Warning off %': '70'};
      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      for (final e in values.entries) {
        await t.enterText(field(e.key), e.value);
        await t.pump();
      }
      await tap('Save limit');
      expect(calls.last['fields'], {'Currency': 'USD', ...values});
      expect(calls.last['page'], 'budgets');
      expect(find.text('75 s · 100 Cent'), findsOneWidget);
      interrupt = true;
      await tap('Update status');
      expect(find.text('Please reload.'), findsOneWidget);
      expect(save, findsNothing);
      interrupt = false;
      await tap('Update status');
      expect(calls.where((e) => e['op'] == 'limit'), hasLength(1));
      expect(find.text('Please reload.'), findsNothing);
      await tap('Budgets');
      expect(find.text('Evidence'), findsNothing);
      await tap('Queue');
      await tap('Show experiments and evidence');
      await tap('Queue');
      await tap('Evidence');
      expect(find.text('No automatic release'), findsNWidgets(2));
      await t.enterText(field('Filtering entries'), '491');
      await t.pumpAndSettle();
      expect(find.text('Web acceptance'), findsNothing);
      expect(
        find.text('491–500 · Total and reference projects'),
        findsOneWidget,
      );
      expect(find.text('No automatic release'), findsOneWidget);
      expect(calls.where((e) => e['page'] == 'phase_review'), hasLength(1));
      expect(t.takeException(), isNull);
    },
  );
}
