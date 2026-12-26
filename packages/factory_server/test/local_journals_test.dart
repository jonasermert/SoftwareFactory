import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late File file;
  late Map<String, dynamic> event;
  late Map<String, dynamic> sample;
  setUp(() {
    final root = Directory.systemTemp.createTempSync('history-');
    addTearDown(() => root.deleteSync(recursive: true));
    file = File(p.join(root.path, 'journal.sqlite'));
    event = {
      'account': 'a',
      'operation': '1',
      'action': 'queue',
      'versions': <String, dynamic>{
        'base': {'x': 1},
        'local': {'x': 2, 'y': 1},
        'remote': {'x': 3, 'z': 2},
      },
    };
    sample = {
      'project': 'app',
      'commit': 'a' * 40,
      'sdk': '3',
      'platform': 'web',
      'fixture': 'light',
      'run': 'one',
      'tests': {'login': 'passed'},
      'coverage': {
        'login': ['lib/a.dart'],
      },
      'full': true,
    };
  });
  test('consecutive full evidence at one revision and environment, idempotent imports', () {
    final history = TestRunHistory(file);
    dynamic result() => history.query('app', 'a' * 40, minimum: 2).values.first;
    history
      ..append(sample)
      ..append({...sample, 'ignored': 'unknown'})
      ..append({...sample, 'run': 'other', 'commit': 'b' * 40});
    expect(result()['confirmed'], isEmpty);
    expect(
      () => history.append({
        ...sample,
        'tests': {'login': 'failed'},
      }),
      throwsA(isA<Denied>()),
    );
    history
      ..append({...sample, 'run': 'two', 'coverage': <String, dynamic>{}})
      ..append({...sample, 'run': 'three'});
    expect(result()['confirmed'], isEmpty);
    history.append({
      ...sample,
      'run': 'four',
      'coverage': {
        'login': ['lib/b.dart'],
      },
    });
    expect(result()['confirmed'], ['login']);
    expect(result()['coverage']['login'], ['lib/b.dart']);
    history.append({...sample, 'run': 'five', 'full': false});
    expect(result()['confirmed'], isEmpty);
    expect(result()['coverage']['login'], ['lib/b.dart']);
    history.append({...sample, 'run': 'six', 'fixture': 'dark'});
    expect(history.query('app', 'a' * 40).length, 2);
    expect(history.query('other', 'a' * 40), isEmpty);
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      final rows = db.select('SELECT * FROM samples ORDER BY id');
      expect(rows.length, 7);
      expect(rows.first['environment'], '["3", "web", "light"]');
      expect(rows.first['body'], isNot(contains('unknown')));
    } finally {
      db.close();
    }
  });
  test('unknown outcomes and foreign test paths never enter the database', () {
    for (final updates in <Map<String, dynamic>>[
      {'full': 1},
      {'project': ''},
      {'commit': 'Z' * 40},
      {
        'tests': {'login': 'ok'},
      },
      {
        'coverage': {
          'other': ['lib/a.dart'],
        },
      },
      {
        'coverage': {
          'login': [''],
        },
      },
    ]) {
      expect(
        () => TestRunHistory(file).append({...sample, ...updates}),
        throwsA(anything),
      );
    }
    expect(file.existsSync(), isFalse);
    expect(
      () => TestRunHistory(file).query('app', 'a' * 40),
      throwsA(anything),
    );
    expect(file.existsSync(), isFalse);
  });
  dynamic action(String op, [Map<String, dynamic> data = const {}]) =>
      offlineJournal(file, {...event, 'action': op, ...data});
  test('retry operations after reopen, decide conflicts and acknowledge exactly once', () {
    expect(action('queue')['blocked'], ['x']);
    const decision = {
      'choose': {'x': 'remote'},
    };
    expect(action('resolve', decision)['merged'], {'x': 3, 'y': 1, 'z': 2});
    expect(action('queue')['decision'], {'x': 'remote'});
    expect(action('resolve', decision), action('read'));
    expect(
      () => action('resolve', {
        'choose': {'x': 'local'},
      }),
      throwsA(isA<Denied>()),
    );
    expect(action('list'), [
      {'operation': '1', 'status': 'pending'},
    ]);
    expect(action('ack', {'receipt': 'r1'}), action('ack', {'receipt': 'r1'}));
    expect(() => action('ack', {'receipt': 'r2'}), throwsA(isA<Denied>()));
    expect(action('list', {'account': 'other'}), isEmpty);
  });
  test('block account changes, payload reuse and early receipts without partial writes', () {
    final original = action('queue');
    expect(() => action('list', {'account': 'b'}), throwsA(isA<Denied>()));
    expect(() => action('ack', {'receipt': 'early'}), throwsA(isA<Denied>()));
    expect(
      () => action('queue', {'versions': <String, dynamic>{}}),
      throwsA(isA<Denied>()),
    );
    for (final choice in [
      <String, String>{},
      {'x': 'missing'},
      {'x': 'local', 'y': 'remote'},
    ]) {
      expect(
        () => action('resolve', {'choose': choice}),
        throwsA(isA<Denied>()),
      );
    }
    expect(action('read'), original);
  });
  test('choosing a deletion preserves absence', () {
    event['versions']['local'] = <String, dynamic>{};
    action('queue');
    expect(
      action('resolve', {
        'choose': {'x': 'local'},
      })['merged'],
      {'z': 2},
    );
  });
  test('configured resolution distinguishes null from missing and stores escaped JSON', () {
    event['versions'] = {
      'base': {
        'snapshot': {'title': 'alt'},
        'rules': {'title': 'local'},
      },
      'local': {'title': 'Ü 🔧', 'null': null},
      'remote': {'title': 'new'},
    };
    final result = action('queue');
    expect(result['merged'], {'title': 'Ü 🔧', 'null': null});
    expect(result['status'], 'pending');
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      final raw = db
          .select('SELECT payload FROM factory_events')
          .single['payload'];
      expect(raw, contains(r'"title":"\u00dc \ud83d\udd27"'));
    } finally {
      db.close();
    }
  });
  test(
    'block redirected database, parent and sidecars before opening any journal',
    () {
      final safe = Directory(file.parent.resolveSymbolicLinksSync());
      final actual = File(p.join(safe.path, 'original.sqlite'));
      TestRunHistory(actual).append(sample);
      final before = actual.readAsBytesSync();
      Link(file.path).createSync(actual.path);
      expect(() => TestRunHistory(file).append(sample), throwsA(isA<Denied>()));
      final folder = Directory(p.join(safe.path, 'target'))..createSync();
      final shortcut = Link(p.join(safe.path, 'link'))..createSync(folder.path);
      final redirected = File(p.join(shortcut.path, 'db.sqlite'));
      expect(
        () => TestRunHistory(redirected).append(sample),
        throwsA(isA<Denied>()),
      );
      expect(folder.listSync(), isEmpty);
      for (final suffix in ['-shm', '-wal', '-journal']) {
        final side = Link('${actual.path}$suffix')
          ..createSync(File(p.join(safe.path, 'missing')).path);
        expect(
          () => TestRunHistory(actual).append(sample),
          throwsA(isA<Denied>()),
        );
        side.deleteSync();
      }
      expect(actual.readAsBytesSync(), before);
    },
    skip: Platform.isWindows ? 'Link creation may require privileges' : false,
  );
}
