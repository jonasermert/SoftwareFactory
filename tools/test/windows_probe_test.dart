import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_core/orders.dart' show orderHash;
import 'package:test/test.dart';

import '../check_distribution.dart' show checkWindows;
import '../windows_probe.dart' show verifyEngineReplies, verifyUninstall;

Map<String, dynamic> task() => {
  'id': 1,
  'title': 'Setup-Probe',
  'revision': 1,
  'project': 'demobooks',
  'events': [
    {'kind': 'created', 'message': 'Setup-Probe'},
  ],
};

List<dynamic> replies({bool restored = true}) => [
  for (final (index, status) in [
    401,
    200,
    200,
    200,
    200,
    200,
    200,
    200,
    401,
  ].indexed)
    <String, dynamic>{
      'status': status,
      'body': switch (index) {
        2 => <String, dynamic>{
          'tasks': [if (restored) task()],
          'projects': [
            for (final project in ['demomeals', 'demonested', 'demobooks'])
              {'key': project},
          ],
        },
        3 => <String, dynamic>{
          'tasks': [task()],
        },
        6 => <String, dynamic>{
          'integrity': true,
          'backups': [
            {'file': 'manual-01.sqlite3'},
          ],
        },
        4 => <String, dynamic>{'installed': '2.0.0'},
        5 => <String, dynamic>{'history': []},
        _ => <String, dynamic>{},
      },
    },
];

void main() {
  test('uninstall preserves the full closed profile and its backups', () async {
    final profile = await Directory.systemTemp.createTemp('probe-uninstall-');
    addTearDown(() => profile.delete(recursive: true));
    final folder = await Directory('${profile.path}/backups').create();
    const stem = 'manual-20261225-013000-abcdef12';
    const name = '$stem.sqlite3';
    final db = File('${profile.path}/board.sqlite3');
    final copy = File('${folder.path}/$name');
    final manifest = File('${folder.path}/$stem.sha256');
    final wal = File('${db.path}-wal');
    const inventory = {
      'integrity': true,
      'backups': [
        {'file': name, 'size': 3},
      ],
    };
    Future<String> save(String contents) async {
      final digest = sha256.convert(contents.codeUnits).toString();
      await copy.writeAsString(contents);
      await manifest.writeAsString(digest);
      return digest;
    }

    await db.writeAsString('db');
    final original = (name, await save('old'));
    final older = File('${folder.path}/daily-20261224-013000-abcdef12.sqlite3')
      ..writeAsStringSync('previous backup');
    final reports = Directory('${profile.path}/runs')..createSync();
    final report = File('${reports.path}/Prüfung.json')
      ..writeAsStringSync('{"status":"failed","tests":1}');
    Future<void> check(Future<void> Function() remove) =>
        verifyUninstall(profile, inventory, original, remove);
    await check(() async {});
    await expectLater(
      check(() async {
        await older.delete();
      }),
      throwsStateError,
    );
    await expectLater(
      check(() async {
        await report.writeAsString('{"status":"passed","tests":1}');
      }),
      throwsStateError,
    );
    await expectLater(
      check(() async {
        await reports.rename('${profile.path}/renamed');
      }),
      throwsStateError,
    );
    await expectLater(
      check(() async {
        await wal.writeAsString('uncommitted');
      }),
      throwsStateError,
    );
    await expectLater(
      check(() async => fail('unsealed profile')),
      throwsStateError,
    );
    await wal.delete();
    await expectLater(
      check(() async {
        await db.writeAsString('DB');
      }),
      throwsStateError,
    );
    await expectLater(
      check(() async {
        await save('new');
      }),
      throwsStateError,
    );
    await save('old');
    await expectLater(
      check(() async {
        await manifest.delete();
      }),
      throwsStateError,
    );
  });

  int read(List<dynamic> input, {bool first = false, int code = 0}) =>
      verifyEngineReplies(
        input,
        code: code,
        first: first,
        expectedCard: first ? null : orderHash(task()),
      );
  test('setup can have an empty board and login must restore the task', () {
    expect(read(replies(restored: false), first: true), 3);
    expect(() => read(replies(), first: true), throwsStateError);
    expect(read(replies()), 3);
    expect(() => read(replies(restored: false)), throwsStateError);
  });
  test('creation must return a real task and creation event before backup', () {
    for (final fields in <Map<String, dynamic>>[
      {'project': 'demonested'},
      {'revision': 2},
      {'events': []},
      {
        'events': [
          {'kind': 'edited'},
        ],
      },
      {'id': 0},
    ]) {
      final data = replies(restored: false);
      data[3]['body']['tasks'].single.addAll(fields);
      expect(() => read(data, first: true), throwsStateError);
    }
  });
  test('both reads must retain the exact task across reinstall', () {
    for (final index in [2, 3]) {
      for (final fields in <Map<String, dynamic>>[
        {'id': 2},
        {
          'events': [
            {'kind': 'created', 'message': 'changed'},
          ],
        },
      ]) {
        final data = replies();
        data[index]['body']['tasks'].single.addAll(fields);
        expect(() => read(data), throwsStateError);
      }
      final duplicate = replies();
      duplicate[index]['body']['tasks'].add(task());
      expect(() => read(duplicate), throwsStateError);
    }
  });
  test('checks every status including login, anonymous access and logout', () {
    for (var i = 0; i < 9; i++) {
      final data = replies();
      data[i]['status'] = data[i]['status'] == 401 ? 200 : 401;
      expect(() => read(data), throwsStateError, reason: 'reply $i');
    }
    final malformed = replies();
    malformed[1]['status'] = '200';
    expect(() => read(malformed), throwsStateError);
    expect(() => read(replies()..removeLast()), throwsStateError);
    expect(() => read(replies(), code: 1), throwsStateError);
  });
  for (final (index, key, value) in <(int, String, dynamic)>[
    (
      2,
      'projects',
      [
        {'key': 'demobooks'},
        {'key': 'demonested'},
      ],
    ),
    (
      2,
      'tasks',
      [
        {'title': 'Other'},
      ],
    ),
    (6, 'integrity', false),
    (
      6,
      'backups',
      [
        {'file': 'daily-01.sqlite3'},
      ],
    ),
    (4, 'installed', ''),
    (5, 'history', [{}]),
    (5, 'history', null),
  ]) {
    test('rejects invalid $key = $value', () {
      final data = replies();
      data[index]['body'][key] = value;
      expect(() => read(data), throwsStateError);
    });
  }
  if (!Platform.isWindows) {
    test('both installers refuse to run outside Windows', () async {
      for (final trial in [true, false]) {
        await expectLater(checkWindows(trial: trial), throwsStateError);
      }
    });
  }
}
