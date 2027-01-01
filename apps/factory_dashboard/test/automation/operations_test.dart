import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/platform/export_name.dart';
import 'package:factory_dashboard/automation/operations.dart';

void main() {
  testDashboard(
    'a narrow area search stays local until a visible area is chosen',
    (t) async {
      await t.resize(390, 850);
      final calls = <Map>[];
      await t.show(
        TestApp(
          home: Operations(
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
      );
      await t.pump();
      Future<void> tap(Finder item) async {
        await t.tap(item);
        await t.pump();
      }

      Finder field(String label) =>
          see.where((w) => w is TextField && w.decoration.labelText == label);
      final search = see.byTooltip('Find area');
      await t.enterText(field('Filtering entries'), 'item');
      await tap(search);
      await t.enterText(field('Find area'), 'stable_gate');
      await t.pump();
      expect(see.text('No hits'), findsOneComponent);
      await tap(see.text('Cancel'));
      expect(see.text('item'), findsOneComponent);
      expect(see.text('Queue item'), findsOneComponent);
      await tap(search);
      await t.enterText(field('Find area'), 'GROUP');
      await t.pump();
      await t.submit();
      await t.pump();
      expect(see.text('Group 1'), findsOneComponent);
      expect(calls, hasLength(1));
      await t.enterText(field('Find area'), ' PhAsE_ReVieW ');
      await t.pump();
      expect(see.text('Evidence 208–500'), findsOneComponent);
      await t.submit();
      await t.pump();
      expect(calls, hasLength(2));
      expect(calls.last, {
        'action': 'operations',
        'page': 'phase_review',
        'cursor': 0,
        'project': 'demo',
      });
      expect(see.text('No automatic release'), findsOneComponent);
      expect(t.tagsAround(see.text('No automatic release')), contains('h3'));

      expect(see.text('item'), findsNothing);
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

  testDashboard('operations exports remain distinct from analysis and review', (
    t,
  ) async {
    final saved = <(String?, String)>[];
    await t.show(
      TestApp(
        home: Operations(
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
    );
    await t.pump();
    final buttons = see.text('Export report');
    expect(buttons, findsNComponents(2));
    for (final button in [buttons.first, buttons.last]) {
      await t.tap(button);
      await t.pump();
    }
    expect(saved, [
      ('factory-report.json', '{"run":1}'),
      ('factory-report.md', '# Check\n'),
    ]);
  });

  testDashboard(
    'timeline merges steps of one run, filters and recovers in the selected project',
    (t) async {
      await t.resize(390, 850);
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
      await t.show(
        TestApp(
          home: Operations(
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
      );
      await t.pump();
      Future<void> tap(String label) async {
        final item = see.text(label).last;
        await t.pump();
        await t.tap(item);
        await t.pump();
      }

      await t.choose(see.text('first'), 'second');
      await t.choose(see.text('Queue'), 'Timeline');
      expect(see.text('Open test report'), findsNComponents(2));
      expect(see.text('Running'), findsOneComponent);
      await t.enterText(see.byType(TextField), 'Tree');
      await t.pump();
      await tap('Update status');
      expect(calls.last['cursor'], 2);
      expect(see.text('Tree'), findsOneComponent);
      expect(see.text('qa · commit'), findsNothing);
      expect(see.text('Passed'), findsOneComponent);
      await tap('Open test report');
      expect(calls.last['ref'], 'job');
      expect(calls.last['cursor'], 3);
      expect(see.text('Check report · job'), findsOneComponent);
      expect(see.text('Passed'), findsNComponents(2));
      for (final broken in ['offline', 'scope', 'cursor']) {
        failure = broken;
        await tap('Update status');
        expect(see.text('Please reload.'), findsOneComponent);
        expect(see.text('Open test report'), findsNothing);
        expect(see.text('Export report'), findsNothing);
        failure = '';
        await tap('Update status');
        expect(calls.last['page'], 'timeline');
        expect(calls.last['cursor'], 0);
        expect(calls.last['project'], 'second');
        expect(see.text('Open test report'), findsNComponents(2));
        expect(see.text('Please reload.'), findsNothing);
      }
      expect(calls.where((c) => c['op'] != null), hasLength(1));
    },
  );
  testDashboard('Queue actions use the selected project and stable id', (
    t,
  ) async {
    await t.resize(380, 840);
    Map? sent;
    await t.show(
      TestApp(
        home: Operations(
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
    );
    await t.pump();
    await t.tap(see.text('Start'));
    await t.pump();
    expect(sent?['ref'], 'id1');
    expect(sent?['project'], 'demo');
    expect(see.text('Running'), findsOneComponent);
  });
  testDashboard(
    'Narrow operations preserve project, validate limits and recover after errors',
    (t) async {
      await t.resize(390, 850);
      final calls = <Map>[];
      var interrupt = false;
      await t.show(
        TestApp(
          home: Operations(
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
      );
      await t.pump();
      Future<void> tap(String label) async {
        final f = see.text(label).last;
        await t.pump();
        await t.tap(f);
        await t.pump();
      }

      await t.choose(see.text('Queue'), 'Budgets');
      final save = see.withText(OutlinedButton, 'Save limit');
      expect(t.component<OutlinedButton>(save).onPressed, isNull);
      await t.choose(
        see.where(
          (c) => c is DropdownButton && c.decoration?.labelText == 'Currency',
        ),
        'USD',
      );
      const values = {'Seconds': '75', 'Cent': '100', 'Warning off %': '70'};
      Finder field(String label) =>
          see.where((w) => w is TextField && w.decoration.labelText == label);
      for (final e in values.entries) {
        await t.enterText(field(e.key), e.value);
        await t.pump();
      }
      await tap('Save limit');
      expect(calls.last['fields'], {'Currency': 'USD', ...values});
      expect(calls.last['page'], 'budgets');
      expect(see.text('75 s · 100 Cent'), findsOneComponent);
      interrupt = true;
      await tap('Update status');
      expect(see.text('Please reload.'), findsOneComponent);
      expect(save, findsNothing);
      interrupt = false;
      await tap('Update status');
      expect(calls.where((e) => e['op'] == 'limit'), hasLength(1));
      expect(see.text('Please reload.'), findsNothing);
      expect(see.text('Evidence'), findsNothing);
      await t.choose(see.text('Budgets'), 'Queue');
      await tap('Show experiments and evidence');
      await t.choose(see.text('Queue'), 'Evidence');
      expect(see.text('No automatic release'), findsNComponents(2));
      await t.enterText(field('Filtering entries'), '491');
      await t.pump();
      expect(see.text('Web acceptance'), findsNothing);
      expect(
        see.text('491–500 · Total and reference projects'),
        findsOneComponent,
      );
      expect(see.text('No automatic release'), findsOneComponent);
      expect(calls.where((e) => e['page'] == 'phase_review'), hasLength(1));
    },
  );
}
