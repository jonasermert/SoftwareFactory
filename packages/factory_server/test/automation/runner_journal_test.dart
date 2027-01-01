import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

bool _claim(String path) =>
    RunnerJournal(File(path)).claim('host', ['flutter'], ['p'], 1, 10) != null;

String _deliverLate(String path, String ticket) {
  final bytes = utf8.encode('old');
  return RunnerJournal(File(path))
      .deliver(jsonDecode(ticket), 6, bytes, sha256.convert(bytes).toString());
}

void main() {
  late File file;
  late RunnerJournal journal;
  final data = utf8.encode('ok');
  final digest = sha256.convert(data).toString();
  setUp(() {
    final root = Directory.systemTemp.createTempSync('runner-');
    addTearDown(() => root.deleteSync(recursive: true));
    file = File(p.join(root.path, 'jobs.db'));
    journal = RunnerJournal(file)..enqueue('one', 'p', 'flutter');
  });
  Map<String, dynamic>? claim([int now = 1]) =>
      journal.claim('host', ['flutter'], ['p', 'q'], now, 10);

  test(
    'lease renewal keeps progress, expiry fences a late delivery and retry',
    () {
      final a = claim()!;
      expect(journal.heartbeat(a, 3, 10, progress: 'tests'), isTrue);
      expect(journal.heartbeat(a, 4, 10), isTrue);
      final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
      try {
        expect(
          db.select('SELECT progress FROM jobs').single['progress'],
          'tests',
        );
      } finally {
        db.close();
      }
      expect(claim(13), isNull);
      final b = claim(14)!;
      expect(b['generation'], greaterThan(a['generation']));
      expect(journal.heartbeat(a, 14, 10), isFalse);
      expect(journal.deliver(a, 15, data, digest), 'quarantined');
      expect(() => journal.deliver(b, 15, [1], digest), throwsA(isA<Denied>()));
      expect(journal.deliver(b, 16, [111, 107], digest), 'accepted');
      expect(journal.deliver(b, 17, data, digest), 'duplicate');
      expect(claim(200), isNull);
    },
  );
  test(
    'a late runner cannot replace the accepted artifact after reassignment',
    () async {
      final old = journal.claim('a', ['flutter'], ['p'], 1, 2)!;
      final fresh = journal.claim('b', ['flutter'], ['p'], 4, 8)!;
      final bytes = utf8.encode('new');
      expect(
        journal.deliver(fresh, 5, bytes, sha256.convert(bytes).toString()),
        'accepted',
      );
      // A second Dart process would read the shared native_assets.yaml, which
      // parallel test runs point at their own, short-lived SQLite copy.
      final path = file.path;
      final ticket = jsonEncode(old);
      expect(
        await Isolate.run(() => _deliverLate(path, ticket)),
        'quarantined',
      );
      final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
      try {
        expect(db.select('SELECT data FROM artifacts').single['data'], bytes);
        expect(
          db.select('SELECT generation FROM rejected').single['generation'],
          old['generation'],
        );
      } finally {
        db.close();
      }
    },
  );

  test('per-project dispatch fairness and capability restrictions', () {
    expect(journal.claim('host', ['dart'], ['p'], 1, 10), isNull);
    expect(journal.claim('host', ['flutter'], ['q'], 1, 10), isNull);
    journal
      ..enqueue('two', 'p', 'flutter')
      ..enqueue('three', 'q', 'flutter');
    expect(
      [for (var i = 0; i < 3; i++) claim()!['job']],
      ['one', 'three', 'two'],
    );
  });
  test('only one concurrent isolate can claim the job', () async {
    final path = file.path;
    final claims = await Future.wait([
      for (var i = 0; i < 4; i++) Isolate.run(() => _claim(path)),
    ]);
    expect(claims.where((result) => result).length, 1);
  });
  test('lost receipt, reassignment, digest conflict and damaged bytes', () {
    final a = claim()!;
    String status(Map<String, dynamic> ticket, int now, [String? hash]) =>
        journal.reconcile(ticket['owner'], [
          {...ticket, 'digest': hash ?? digest},
        ], now).single['status'];
    expect(status(a, 10), 'resend');
    final b = journal.claim('other', ['flutter'], ['p'], 11, 5)!;
    expect(status(a, 12), 'stale');
    expect(status({...b, 'owner': 'host'}, 12), 'stale');
    expect(journal.deliver(b, 12, data, digest), 'accepted');
    expect(status(b, 18), 'acknowledged');
    expect(status(b, 18, '0' * 64), 'conflict');
    expect(() => status(b, 18, 'wrong'), throwsA(isA<Denied>()));
    final db = sqlite3.open(file.path);
    try {
      db.execute("UPDATE artifacts SET data=X'ff'");
    } finally {
      db.close();
    }
    expect(status(b, 18), 'conflict');
    expect(claim(21), isNull);
  });
  test('invalid input cannot allocate a lease', () {
    for (final ttl in [0, -1, 0x7fffffffffffffff]) {
      expect(
        () => journal.claim('host', ['flutter'], ['p'], 1, ttl),
        throwsA(isA<Denied>()),
      );
    }
    expect(() => journal.enqueue('two', ' ', 'test'), throwsA(isA<Denied>()));
    expect(claim()!['generation'], 1);
  });

  group('checkpoints', () {
    late WorkerCheckpoints jobs;
    setUp(() {
      jobs = WorkerCheckpoints(file)
        ..record('job', 0, 'one', 'start', fields: {'limit': 10});
    });
    test('pause on repeats, require resolution and stop again on budget', () {
      jobs.record(
        'job',
        1,
        'one',
        'result',
        fields: {'confirmed': true, 'cost': 1},
      );
      for (final rev in [2, 3]) {
        jobs.record(
          'job',
          rev,
          'one',
          'result',
          fields: {'confirmed': false, 'cost': 1, 'failure': 'timeout'},
        );
      }
      final latest = WorkerCheckpoints(file).history('job').last['state'];
      expect(latest['reasons'], ['repeated']);
      expect(latest['cursor'], 1);
      expect(
        () => jobs.record(
          'job',
          4,
          'one',
          'result',
          fields: {'confirmed': true, 'cost': 1},
        ),
        throwsA(isA<Denied>()),
      );
      expect(
        () =>
            jobs.record('job', 4, 'one', 'resume', fields: {'resolution': ' '}),
        throwsA(isA<Denied>()),
      );
      jobs.record('job', 4, 'one', 'resume', fields: {'resolution': 'fixed'});
      final state = jobs.record(
        'job',
        5,
        'one',
        'result',
        fields: {'confirmed': true, 'cost': 7},
      );
      expect(state['cursor'], 2);
      expect(state['reasons'], ['budget']);
      expect(
        () => jobs.record(
          'job',
          6,
          'one',
          'resume',
          fields: {'resolution': 'fixed'},
        ),
        throwsA(isA<Denied>()),
      );
      expect(
        jobs.record(
          'job',
          6,
          'one',
          'resume',
          fields: {'resolution': 'raised', 'limit': 12},
        )['paused'],
        isFalse,
      );
      expect(jobs.history('job'), hasLength(7));
    });
    test('handover requires independent owner, changed role, complete proof and fresh revision', () {
      final report = {
        'files': ['ä.dart'],
        'tests': ['b'],
        'questions': [],
        'risks': [],
      };
      final input = {'owner': 'two', 'role': 'review', 'report': report};
      for (final bad in <Map<String, dynamic>>[
        {'owner': ' ONE '},
        {'role': 'plan'},
        {
          'report': {...report, 'diff': []},
        },
        {
          'report': {...report, 'tests': []},
        },
      ]) {
        expect(
          () => jobs.record(
            'job',
            1,
            'one',
            'handover',
            fields: {...input, ...bad},
          ),
          throwsA(isA<Denied>()),
        );
      }
      final handover = jobs.record('job', 1, 'one', 'handover', fields: input);
      expect(
        handover['receipt'],
        '526600872b26f5f85809940ec0b1d5fd6403cfa9ce5d1df6fd45de71a2ed674e',
      );
      for (final (actor, rev) in [('one', 2), ('two', 1)]) {
        expect(
          () => jobs.record(
            'job',
            rev,
            actor,
            'result',
            fields: {'cost': 1, 'confirmed': true},
          ),
          throwsA(isA<Denied>()),
        );
      }
      final state = jobs.record(
        'job',
        2,
        'two',
        'result',
        fields: {'cost': 1, 'confirmed': true, 'unclear': true},
      );
      expect(state['reasons'], ['unclear']);
      expect(jobs.history('job'), hasLength(3));
    });
  });
}
