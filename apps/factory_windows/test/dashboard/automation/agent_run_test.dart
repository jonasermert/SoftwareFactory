import 'dart:convert';

import 'package:factory_windows/dashboard/automation/agent_run.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final order = {
    'taskId': 2,
    'project': 'demo',
    'repository': 'sample_apps/demo',
    'version': 3,
    'sha256': 'a' * 64,
    'commit': 'b' * 40,
  };
  Map<String, dynamic> run(String status, [Map more = const {}]) => {
    'id': 'run1',
    'project': 'demo',
    'task': 2,
    'version': 3,
    'commit': 'b' * 40,
    'status': status,
    'spent': 0.42,
    'limit': 250,
    'attempt': 1,
    'output': 'On it',
    ...more,
  };
  late List<Map> calls;
  late Map<String, dynamic> Function(Map) answer;
  late List<String> opened;

  Future<void> show(WidgetTester t) async {
    calls = [];
    opened = [];
    await t.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AgentRunPanel(
              order: order,
              open: opened.add,
              request: (route, body) async {
                expect(route, 'agent');
                final data = jsonDecode(body) as Map;
                expect(data['project'], 'demo');
                expect(data['task'], 2);
                calls.add(data);
                return jsonEncode(answer(data));
              },
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  Map<String, dynamic> reply(
    List runs, {
    bool enabled = true,
    bool own = false,
    bool server = true,
    bool local = false,
  }) => {
    'keys': {'own': own, 'server': server, 'local': local},
    'localModel': local ? 'small:1b' : '',
    'enabled': enabled,
    'model': 'claude-opus-5-6',
    'attempts': 3,
    'busy': runs.any((row) => row['status'] == 'running'),
    'runs': runs,
  };

  testWidgets('a run needs a limit and a confirmation, a draft its own', (
    t,
  ) async {
    var runs = <Map<String, dynamic>>[];
    answer = (_) => reply(runs);
    await show(t);
    final start = find.widgetWithText(FilledButton, 'Start agent');
    final field = find.byKey(const ValueKey('agent-limit'));
    await t.enterText(field, '0.1');
    await t.tap(start);
    await t.pumpAndSettle();
    expect(find.textContaining('between 0.50 and 100'), findsOneWidget);
    expect(calls, hasLength(1));

    await t.enterText(field, '2,50');
    await t.tap(start);
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(calls, hasLength(1));
    runs = [
      run('running', {'step': 'agent'}),
    ];
    await t.tap(start);
    await t.pumpAndSettle();
    await t.tap(find.text(r'Start for up to $2.50'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(calls.last, {
      'action': 'start',
      'project': 'demo',
      'task': 2,
      'version': 3,
      'sha256': 'a' * 64,
      'cents': 250,
      'key': 'server',
    });
    expect(find.text('The agent is writing · attempt 1 of 3'), findsOneWidget);
    expect(find.text('Cost · 0.42 of 2.50 US dollars'), findsOneWidget);
    expect(t.widget<FilledButton>(start).onPressed, isNull);
    expect(find.text('Stop the agent'), findsOneWidget);

    // The panel follows the run by itself.
    runs = [
      run('passed', {
        'branch': 'factory/task-2-v3',
        'files': ['lib/main.dart'],
        'checks': [
          {'name': 'test', 'code': 0},
        ],
      }),
    ];
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(calls.last['action'], 'status');
    expect(find.text('✓ test'), findsOneWidget);
    runs = [
      run('passed', {'branch': 'factory/task-2-v3', 'pull': 7}),
    ];
    await t.tap(find.text('Create draft pull request'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('factory/task-2-v3 to sample_apps/demo'),
      findsOneWidget,
    );
    await t.tap(find.text('Push and create draft'));
    await t.pumpAndSettle();
    expect(calls.last['action'], 'draft');
    expect(calls.last['id'], 'run1');
    await t.tap(find.text('Open draft pull request #7 ↗'));
    expect(opened, ['https://github.com/sample_apps/demo/pull/7']);
  });

  testWidgets('the person sees and chooses whose key pays', (t) async {
    answer = (_) => reply([], server: false);
    await show(t);
    await t.pump();
    final start = find.widgetWithText(FilledButton, 'Start agent');
    expect(t.widget<FilledButton>(start).onPressed, isNull);
    expect(
      find.textContaining('No Anthropic key and no local'),
      findsOneWidget,
    );

    await t.pumpWidget(const SizedBox());
    answer = (_) => reply([
      run('passed', {'key': 'own', 'by': 'mira'}),
    ], own: true);
    await show(t);
    await t.pump();
    expect(find.text('Paid with the personal key of mira'), findsOneWidget);
    // An own key comes first, the other one needs a choice.
    await t.tap(start);
    await t.pumpAndSettle();
    expect(find.textContaining('Your own Anthropic key pays'), findsOneWidget);
    await t.tap(find.text(r'Start for up to $5.00'));
    await t.pumpAndSettle();
    expect(calls.last['key'], 'own');
    await t.tap(find.text('Server key'));
    await t.pumpAndSettle();
    await t.tap(start);
    await t.pumpAndSettle();
    expect(find.textContaining('not yours'), findsOneWidget);
    await t.tap(find.text(r'Start for up to $5.00'));
    await t.pumpAndSettle();
    expect(calls.last['key'], 'server');
  });

  testWidgets('a local model needs no limit and shows no cost', (t) async {
    answer = (_) => reply(
      [
        run('passed', {
          'key': 'local',
          'model': 'small:1b',
          'spent': 0,
          'limit': 0,
        }),
      ],
      server: false,
      local: true,
    );
    await show(t);
    await t.pump();
    expect(find.text('Local model small:1b · no cost'), findsOneWidget);
    expect(find.textContaining('US dollars'), findsNothing);
    expect(find.textContaining('Paid with'), findsNothing);
    await t.tap(find.text('Start agent'));
    await t.pumpAndSettle();
    expect(find.textContaining('not to Anthropic'), findsOneWidget);
    await t.tap(find.text('Start with the local model'));
    await t.pumpAndSettle();
    expect(calls.last['key'], 'local');
    expect(calls.last['cents'], 0);

    // With a key as well, the paid choice stays first and visible.
    await t.pumpWidget(const SizedBox());
    answer = (_) => reply([], local: true);
    await show(t);
    await t.pump();
    expect(find.byKey(const ValueKey('agent-limit')), findsOneWidget);
    await t.tap(find.text('Local model · free'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('agent-limit')), findsNothing);
  });

  testWidgets('without the containers nothing can start', (t) async {
    answer = (_) => reply([], enabled: false);
    await show(t);
    await t.pump();
    expect(find.text('Start agent'), findsNothing);
    expect(find.textContaining('Agent runs'), findsOneWidget);
  });

  testWidgets('refusals are explained and foreign runs are not shown', (
    t,
  ) async {
    answer = (data) =>
        data['action'] == 'start' ? {'error': 'budget'} : reply([]);
    await show(t);
    await t.pump();
    await t.tap(find.text('Start agent'));
    await t.pumpAndSettle();
    await t.tap(find.text(r'Start for up to $5.00'));
    await t.pumpAndSettle();
    expect(find.textContaining('is exhausted'), findsOneWidget);
    answer = (_) => reply([
      run('passed', {'project': 'other'}),
    ]);
    await show(t);
    await t.pump();
    await t.pumpWidget(const SizedBox());
  });
}
