import 'dart:convert';

import 'package:test/test.dart';

import '../../checks/check_linux_transfer.dart'
    show transferDigest, verifyTransfer, verifyTransferDoctor;

void main() {
  const doctor = {
    'root': '/private/path',
    'dart': '3.14.4 on "linux_x64"',
    'passed': true,
    'workspace': true,
    'flutter': true,
    'git': true,
    'gh': false,
    'sqlite3': true,
    'fts5': true,
  };
  test('doctor requires the target runtime, successful process and mandatory checks', () {
    final output = jsonEncode(doctor);
    verifyTransferDoctor('amd64', 0, output);
    expect(() => verifyTransferDoctor('arm64', 0, output), throwsStateError);
    expect(() => verifyTransferDoctor('amd64', 1, output), throwsStateError);
    expect(
      () => verifyTransferDoctor(
        'amd64',
        0,
        jsonEncode({...doctor, 'passed': false}),
      ),
      throwsStateError,
    );
  });
  test('doctor names missing capabilities without disclosing host paths', () {
    final output = jsonEncode({...doctor, 'flutter': false, 'workspace': null});
    expect(
      () => verifyTransferDoctor('amd64', 1, output),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'Linux transfer failed at amd64 doctor (flutter, workspace)',
        ),
      ),
    );
    for (final invalid in ['/private/path', '[]']) {
      expect(() => verifyTransferDoctor('amd64', 0, invalid), throwsStateError);
    }
  });

  Map<String, dynamic> profile({bool updated = false}) => {
    'milestones': [],
    'views': [
      {
        'id': 3,
        'name': updated ? 'Übergabe ARM64' : 'Übergabe AMD64',
        'startup': true,
        'revision': updated ? 3 : 2,
        'filters': {
          'search': updated ? 'ARM64' : 'München',
          'sort': updated ? 'oldest' : 'due',
        },
      },
    ],
    'tasks': [
      if (updated)
        {
          'id': 42,
          'project': 'demobooks',
          'title': 'ARM64',
          'state': 'todo',
          'revision': 1,
          'events': [
            {'kind': 'created', 'message': 'Task created'},
          ],
        },
      {
        'id': 37,
        'project': 'demobooks',
        'title': 'Baseline München',
        'state': 'todo',
        'archived': false,
        'due': '2028-02-29',
        'revision': updated ? 3 : 2,
        'labels': ['Übergabe'],
        'checklist': [
          {'title': 'Daten prüfen', 'done': true},
        ],
        'events': [
          if (updated) {'kind': 'comment', 'message': 'Übernahme ARM64'},
          {'kind': 'comment', 'message': 'Geprüft · ÄÖÜ'},
          {'kind': 'created', 'message': 'Task created'},
        ],
      },
    ],
  };

  test(
    'both directions preserve the baseline identity and ordered history',
    () {
      verifyTransfer(profile(), 37, afterArmWrite: false);
      verifyTransfer(
        profile(updated: true),
        37,
        afterArmWrite: true,
        armId: 42,
      );
    },
  );

  test('a partial rollback with just the right title still fails', () {
    final partial = profile(updated: true);
    partial['tasks'].removeAt(0);
    expect(
      () => verifyTransfer(partial, 37, afterArmWrite: false),
      throwsStateError,
    );
  });

  for (final change in <String, void Function(Map)>{
    'identity': (card) => card['id'] = 38,
    'scope': (card) => card['project'] = 'other',
    'state': (card) => card['state'] = 'doing',
    'archived': (card) => card['archived'] = true,
    'creation note': (card) => card['events'].last['message'] = 'changed',
    'revision': (card) => card['revision'] = 2,
    'date': (card) => card['due'] = '2028-03-01',
    'label': (card) => card['labels'] = ['Ubergabe'],
    'flag': (card) => card['checklist'].single['done'] = false,
    'history': (card) => card['events'] = card['events'].reversed.toList(),
    'comment': (card) => card['events'].first['message'] = 'stale',
  }.entries) {
    test('reject changed ${change.key} after the ARM write', () {
      final damaged = profile(updated: true);
      change.value(damaged['tasks'].last);
      expect(
        () => verifyTransfer(damaged, 37, afterArmWrite: true),
        throwsStateError,
      );
    });
  }
  for (final change in <String, void Function(Map)>{
    'identity': (card) => card['id'] = 41,
    'duplicate identity': (card) => card['id'] = 37,
    'state': (card) => card['state'] = 'done',
    'revision': (card) => card['revision'] = 2,
    'history': (card) => card['events'] = [],
    'creation': (card) => card['events'].single['kind'] = 'comment',
  }.entries) {
    test('reject changed ARM card ${change.key} after undo', () {
      final snapshot = profile(updated: true);
      change.value(snapshot['tasks'].first);
      expect(
        () => verifyTransfer(snapshot, 37, afterArmWrite: true, armId: 42),
        throwsStateError,
      );
    });
  }
  test(
    'a transfer receipt binds the entire board and excludes fresh sessions',
    () {
      final original = profile(updated: true);
      final expected = transferDigest(original);
      void check(Map value) => verifyTransfer(
        value,
        37,
        afterArmWrite: true,
        armId: 42,
        expected: expected,
      );
      check({
        'user': {'sid': 4},
        ...Map.fromEntries(original.entries.toList().reversed),
      });
      for (final mutate in <void Function(Map)>[
        (row) => row['views'].clear(),
        (row) => row['views'].single['revision'] = 2,
        (row) => row['views'].single['startup'] = false,
        (row) => row['views'].single['filters']['search'] = 'München',
        (row) => row['tasks'].last['events'].first['at'] = '2026-01-01',
        (row) => row['tasks'].first['description'] = 'changed',
        (row) => row['milestones'].add({'id': 42}),
      ]) {
        final altered = jsonDecode(jsonEncode(original)) as Map;
        mutate(altered);
        expect(() => check(altered), throwsStateError);
      }
      for (final key in ['tasks', 'views', 'milestones']) {
        expect(
          () => transferDigest({...original}..remove(key)),
          throwsStateError,
        );
      }
    },
  );
}
