import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/quality/checks.dart';

const folder = r'C:\Users\You\IdeaProjects\demomeals';
final sample = {
  'id': 'demo',
  'mode': 'test',
  'branch': 'feature/meal-plan',
  'directory': folder,
  'started': '2026-12-18T13:40:00Z',
  'commit': 'd05c9e8f351619f60bb34da1acae37ca415d7e16',
  'changes': 2,
  'seconds': 4.7,
  'code': 0,
  'status': 'passed',
};
final older = {
  ...sample,
  'mode': 'analyze',
  'id': 'old',
  'commit': 'aa12345678901234567890123456789012345678',
  'changes': 0,
  'seconds': 3.2,
};
Future<void> start(
  Tester t,
  Future<Map> Function(Map) reply, {
  String? directory = folder,
}) async {
  await t.show(
    TestApp(
      home: ChecksDialog(
        project: 'demomeals',
        name: 'demomeals',
        directory: directory,
        request: (path, body) async {
          expect(path, 'checks');
          return jsonEncode(await reply(jsonDecode(body)));
        },
      ),
    ),
  );
  await t.pump();
}

void main() {
  testDashboard(
    'status retry keeps the selected run and separates live output',
    (t) async {
      await t.resize(1100, 1000);
      final calls = <Map>[];
      await start(t, (payload) async {
        calls.add(payload);
        if (calls.length == 3) {
          return {
            'active': {
              ...sample,
              'id': 'running',
              'status': 'running',
              'output': 'Still running',
            },
            'history': [],
            'error': 'storage',
          };
        }
        if (calls.length == 4) {
          return {'active': null, 'history': [], 'error': 'storage'};
        }
        return {
          'history': [sample, older],
          'output': payload['selected'] == 'old'
              ? 'Selected analysis'
              : 'Latest result',
          if (calls.length < 3) 'startIssue': 'sdk',
        };
      });
      final old = see.text('flutter analyze · Passed');
      await t.pump();
      await t.tap(old);
      await t.pump();
      expect(see.text('Selected analysis'), findsOneComponent);
      await t.pump();
      await t.tap(see.text('Refresh'));
      await t.pump();
      expect(see.text('Still running'), findsOneComponent);
      expect(see.text('Cancel'), findsOneComponent);
      await t.pump(const Duration(milliseconds: 700));
      await t.pump();
      expect(see.text('Still running'), findsNothing);
      expect(see.text('Selected analysis'), findsOneComponent);
      await t.tap(see.text('Refresh'));
      await t.pump();
      expect(calls, hasLength(5));
      for (final request in calls.skip(1)) {
        expect(request, {
          'action': 'status',
          'key': 'demomeals',
          'selected': 'old',
        });
      }
      expect(see.text('Selected analysis'), findsOneComponent);
    },
  );

  testDashboard(
    'a failed SDK refresh keeps the last output and blocks starts',
    (t) async {
      await t.resize(1100, 1000);
      var requests = 0;
      await start(t, (payload) async {
        expect(payload, {'action': 'status', 'key': 'demomeals'});
        requests++;
        return switch (requests) {
          1 => {
            'history': [],
            'startIssue': 'sdk',
            'output': 'Previous test run',
          },
          2 => {'active': null, 'history': [], 'error': 'storage'},
          3 => {'history': 'invalid'},
          _ => {'history': [], 'output': 'Previous test run'},
        };
      });
      final launch = see.withText(FilledButton, 'flutter test');
      for (final message in ['PATH', 'profile folders', 'local engine']) {
        expect(see.textContaining(message), findsOneComponent);
        expect(see.text('Previous test run'), findsOneComponent);
        expect(t.component<FilledButton>(launch).onPressed, isNull);
        await t.tap(see.text('Refresh'));
        await t.pump();
      }
      expect(requests, 4);
      expect(see.text('Refresh'), findsNothing);
      expect(t.component<FilledButton>(launch).onPressed, isNotNull);
    },
  );

  testDashboard(
    'manual start, live output, bound cancellation and persisted result',
    (t) async {
      final calls = <Map>[];
      await start(t, (payload) async {
        calls.add(payload);
        if (calls.length == 1) return {'history': []};
        if (payload['action'] == 'cancel')
          return {
            'history': [
              {...sample, 'status': 'cancelled', 'code': null},
            ],
            'output': 'Stopped',
          };
        return {
          'history': [],
          'busy': 'demomeals',
          'active': {
            ...sample,
            'status': 'running',
            'code': null,
            'output': calls.length == 2 ? 'Start' : 'Live',
          },
        };
      });
      expect(calls.single['action'], 'status');
      await t.tap(see.text('flutter test'));
      await t.pump();
      expect(calls.last, {
        'key': 'demomeals',
        'action': 'start',
        'mode': 'test',
        'directory': folder,
      });
      expect(see.text('Start'), findsOneComponent);
      await t.pump(const Duration(milliseconds: 800));
      await t.pump();
      expect(see.text('Live'), findsOneComponent);
      await t.tap(see.text('Cancel'));
      await t.pump();
      expect(calls.last['id'], 'demo');
      expect(see.text('Cancelled'), findsOneComponent);
      expect(see.text('Stopped'), findsOneComponent);
    },
  );

  testDashboard('missing SDK gives actionable feedback', (t) async {
    await start(
      t,
      (payload) async =>
          payload['action'] == 'start' ? {'error': 'sdk'} : {'history': []},
    );
    await t.tap(see.text('flutter analyze'));
    await t.pump();
    expect(see.textContaining('PATH'), findsOneComponent);
  });

  testDashboard(
    'history accessible with missing checkout and selection by commit',
    (t) async {
      await t.resize(1100, 1000);
      await start(
        t,
        (payload) async => {
          'history': [sample, older],
          'output': payload['selected'] == 'old'
              ? 'No issues found!'
              : 'All tests passed!',
        },
        directory: null,
      );
      expect(see.textContaining('Checkout not available'), findsOneComponent);
      await t.enterText(see.byType(TextField), 'aa123');
      await t.pump();
      expect(see.text('flutter test · Passed'), findsNothing);
      await t.tap(see.text('flutter analyze · Passed'));
      await t.pump();
      expect(see.text('No issues found!'), findsOneComponent);
    },
  );

  testDashboard('completed check preview', (t) async {
    await t.resize(1040, 940);
    await start(
      t,
      (payload) async => {
        'history': [sample, older],
        'output': '00:00 +0: loading test/meal_plan_test.dart\n00:01 +0: Adds a meal to the weekly plan\n00:02 +1: Keeps selections after restart\n00:04 +2: All tests passed!',
      },
    );
    expect(see.text('Passed'), findsOneComponent);
  });
}
