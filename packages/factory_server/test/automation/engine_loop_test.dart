import 'dart:convert';
import 'dart:io';

import 'package:factory_server/engine_loop.dart';
import 'package:test/test.dart';

void main() {
  test('a stable revision cannot hide lost task details or history', () {
    const first = {'kind': 'created', 'message': 'Task created'};
    const edited = {
      'kind': 'edited',
      'message': 'checklist, description, title',
    };
    const comment = {'kind': 'comment', 'message': 'Prüfung abgeschlossen'};
    const card = {
      'id': 1,
      'title': 'edited',
      'revision': 3,
      'project': 'softwarefactory',
      'state': 'todo',
      'description': 'Übergabe · 東京 🧪',
      'checklist': [
        {'title': 'Sicherung', 'done': true},
        {'title': 'Neustart', 'done': false},
      ],
      'events': [comment, edited, first],
    };
    void compare(Map patch) {
      final current = {...card, ...patch};
      verifyRestartCard({
        'tasks': [jsonDecode(jsonEncode(current))],
      }, card);
    }

    compare({});
    for (final patch in [
      {'project': 'demobooks'},
      {'description': 'Übergabe'},
      {'checklist': card['checklist'].toString()},
      {
        'events': [comment, first],
      },
      {
        'events': [comment, first, edited],
      },
      {
        'events': [
          comment,
          {...edited, 'message': 'title'},
          first,
        ],
      },
      {
        'events': [
          {...comment, 'message': 'other'},
          edited,
          first,
        ],
      },
    ]) {
      expect(() => compare(patch), throwsStateError);
    }
  });
  final binary = Platform.environment['FACTORY_DART_BINARY'];
  test(
    'each cold start requires authentication and rejects stale writes',
    () async {
      final steps = <String>[];
      final result = await exerciseRestarts(
        Directory('../..').absolute,
        [File(binary!).absolute.path, 'desktop'],
        3,
        onStep: steps.add,
      );
      expect(result['backupVerified'], isTrue);
      expect(result['interruptedRunVerified'], isTrue);
      expect(result['tasks'], 1);
      expect(result['elapsedMs'], hasLength(3));
      for (final cycle in [1, 2, 3]) {
        expect(
          steps,
          containsAllInOrder([
            'private session boundary (cycle $cycle)',
            'authentication (cycle $cycle)',
            'stale revision (cycle $cycle)',
            'desktop snapshot (cycle $cycle)',
          ]),
        );
      }
      expect(
        steps,
        containsAllInOrder([
          'prepare interrupted check',
          'queue and report (cycle 2)',
          'queue and report (cycle 3)',
        ]),
      );
      expect(steps.last, 'loopback login and snapshot');
    },
    skip: binary == null ? 'Requires FACTORY_DART_BINARY' : false,
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test('queue, gap and report must describe the same interrupted job', () {
    const run = 'restart-probe';
    const head = 'abcdabcdabcdabcdabcdabcdabcdabcdabcdabcd';
    const state = 'Interrupted · Testing required';
    const queue = {
      'project': 'softwarefactory',
      'cards': [
        {
          'title': '#6 · v1 · $state',
          'lines': [run, head, 'commit ✓'],
          'actions': [
            {'op': 'close', 'ref': run},
          ],
        },
      ],
    };
    const gap = {
      'eventKey': '$run:foreman:Gap',
      'finished': false,
      'title': '#6 v1 · foreman · Gap',
      'lines': [run, state],
    };
    Map timeline({Map patch = const {}, List events = const [gap]}) => {
      'project': 'softwarefactory',
      'cursor': 27,
      'cards': [
        {
          'export': jsonEncode({
            'run': run,
            'head': head,
            'state': 'interrupted',
            'steps': {
              'commit': {'start': 1700000002, 'end': 1700000003, 'ok': true},
            },
            ...patch,
          }),
        },
        ...events,
      ],
    };
    expect(verifyRestartRun(6, queue, timeline()), 27);
    expect(() => verifyRestartRun(7, queue, timeline()), throwsStateError);
    expect(
      () => verifyRestartRun(6, queue, timeline(), previousCursor: 26),
      throwsStateError,
    );
    for (final broken in [
      timeline(events: []),
      timeline(events: [gap, gap]),
      timeline(
        events: [
          {...gap, 'finished': true},
        ],
      ),
      timeline(patch: {'state': 'passed'}),
      timeline(patch: {'run': 'other'}),
      timeline(patch: {'head': '0' * 40}),
      timeline(patch: {'steps': {}}),
    ]) {
      expect(() => verifyRestartRun(6, queue, broken), throwsStateError);
    }
    final card = queue['cards'] as List;
    expect(
      () => verifyRestartRun(6, {
        ...queue,
        'cards': [
          {
            ...card.single as Map,
            'actions': [
              {'op': 'start', 'ref': run},
            ],
          },
        ],
      }, timeline()),
      throwsStateError,
    );
  });

  test('bounds are enforced before starting any engine', () async {
    for (final count in [-1, 0, 1, 101]) {
      await expectLater(
        exerciseRestarts(Directory.current, [], count),
        throwsFormatException,
      );
    }
  });

  test('desktop and web compare id, title, revision and state independently of order', () {
    final first = {
      'id': 1,
      'title': 'synthetic',
      'revision': 1,
      'state': 'open',
    };
    final second = {...first, 'id': 2};
    final expected = taskVersions({
      'tasks': [first, second],
    });
    expect(
      taskVersions({
        'tasks': [
          second,
          {...first, 'extra': 'ignored'},
        ],
      }),
      expected,
    );
    for (final change in [
      {'id': 3},
      {'title': 'other'},
      {'revision': 2},
      {'state': 'doing'},
    ]) {
      expect(
        taskVersions({
          'tasks': [
            second,
            {...first, ...change},
          ],
        }),
        isNot(expected),
      );
    }
  });

  test('a malformed revision cannot establish a baseline', () {
    expect(
      () => taskVersions({
        'tasks': [
          {'id': 1, 'title': 'x', 'revision': '1', 'state': 'open'},
        ],
      }),
      throwsA(isA<TypeError>()),
    );
  });
}
