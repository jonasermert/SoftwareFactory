import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:factory_core/factory_core.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 23), head = 'a' * 40;
  final common = {
    'commit': head,
    'started': now.toIso8601String(),
    'status': 'passed',
  };
  final analyze = {...common, 'mode': 'analyze'};
  final coverage = {
    ...common,
    'mode': 'coverage',
    'coverage': {'covered': 0, 'total': 1, 'minimum': 0},
  };
  test('test_quality_missing_stale_and_mixed_data_never_score requires current, complete, same-commit evidence', () {
    for (final records in <List<RowData>>[
      [],
      [analyze],
      [
        analyze,
        {...coverage, 'changes': 1},
      ],
      [
        analyze,
        {...coverage, 'commit': 'b' * 40},
      ],
      [
        analyze,
        {...coverage, 'status': 'timeout'},
      ],
      [
        analyze,
        {
          ...coverage,
          'started': now.subtract(Duration(days: 31)).toIso8601String(),
        },
      ],
      [
        analyze,
        {...coverage, 'started': now.add(Duration(days: 1)).toIso8601String()},
      ],
    ]) {
      expect(qualitySummary(records, now)['score'], isNull);
    }
    expect(qualitySummary([analyze, coverage], now)['score'], 70);
    // The account clock has whole seconds. A check from the same second counts.
    List<RowData> after(int milliseconds) => [
      for (final row in [analyze, coverage])
        {
          ...row,
          'started': now
              .add(Duration(milliseconds: milliseconds))
              .toIso8601String(),
        },
    ];
    expect(qualitySummary(after(999), now)['score'], 70);
    expect(qualitySummary(after(1000), now)['score'], isNull);
    final packages = qualitySummary([
      {
        ...common,
        'mode': 'outdated',
        'packages': [
          {'name': 'transitive', 'direct': false},
          for (var i = 0; i < 10; i++) {'name': 'dep$i', 'direct': true},
        ],
      },
    ], now)['packages'];
    expect(packages['count'], 10);
    expect(packages['names'], hasLength(8));
  });

  test(
    'test_quality_optional_suite_cannot_hide_a_later_failure despite coverage',
    () {
      final report = <String, dynamic>{
        'head': head,
        'recordedAt': '2026-12-19 08:00:00 UTC',
        'steps': [
          {'name': 'flutter test', 'status': 'passed'},
          {'name': 'flutter test', 'status': 'failed', 'exitCode': 0},
          {'name': 'flutter test', 'status': 'skipped'},
        ],
      };
      expect(reportEvents(report).single['status'], 'failed');
      expect(
        reportEvents({...report, 'diagnosis': 'coverage'}).single['status'],
        'passed',
      );
    },
  );

  test('test_partial_graphql_failure_and_identity validates totals, alias failures, fork and batch boundaries', () async {
    final projects = {
      for (var i = 0; i < 13; i++)
        'p$i': {'repository': 'sample_apps/project$i'},
    };
    final github = GitHubView(projects, projects.keys, {'p4': 8});
    var calls = 0;
    final results = await github.counts(
      projects.keys,
      read: (query) async {
        final offset = 12 * calls++;
        expect(query, contains('totalCount'));
        expect(query, isNot(contains('p12:')));
        return {
          'data': {
            for (var i = 0; i < 12; i++)
              'p$i': {
                'nameWithOwner': i == 5
                    ? 'other/project5'
                    : 'sample_apps/project${i + offset}',
                'databaseId': i,
                'isFork': i == 2,
                'pullRequests': {'totalCount': 43},
                'issues': {'totalCount': i == 3 ? -1 : 29},
              },
          },
          'errors': [
            {
              'path': ['p1'],
            },
          ],
        };
      },
    );
    expect(calls, 2);
    expect(results.keys, containsAll(['p0', 'p12']));
    expect(results['p0']!['pulls'], 43);
    for (final key in ['p1', 'p2', 'p3', 'p4', 'p5'])
      expect(results.containsKey(key), isFalse);
  });

  test('overview uses scoped summaries, preserves stale totals and excludes targeted reruns', () async {
    const key = 'demoexpenses', repo = 'sample_apps/demoexpenses';
    const admin = <String, dynamic>{
      'role': 'admin',
      'sid': 5,
      'name': 'tester',
    };
    const viewer = <String, dynamic>{
      'role': 'viewer',
      'sid': 6,
      'name': 'viewer',
      'projects': [key],
    };
    final state = Directory.systemTemp.createTempSync('overview-');
    addTearDown(() => state.delete(recursive: true));
    final app = await Dashboard.open(
      Directory('../..'),
      state,
      desktopMode: true,
      gitHubView: GitHubView(
        {
          key: {'repository': repo},
        },
        [key],
        {},
      ),
    );
    addTearDown(app.close);
    var online = true;
    final panel = ProjectOverview(
      app,
      read: (query) async {
        if (!online) throw const SocketException('offline');
        return {
          'data': {
            'p0': {
              'nameWithOwner': repo,
              'isFork': false,
              'pullRequests': {'totalCount': 45},
              'issues': {'totalCount': 21},
            },
          },
        };
      },
    );
    await app.db.write(
      () => app.board.change({
        'project': key,
        'title': 'Debt',
        'labels': ['tech-debt'],
      }, admin),
    );
    final db = sqlite3.open(app.checks.filename);
    try {
      db.execute(
        'CREATE TABLE checks(id TEXT PRIMARY KEY,project TEXT,summary TEXT,output TEXT)',
      );
      final rows = [
        {
          ...analyze,
          'status': 'failed',
          'findings': {'warning': 2},
        },
        {
          ...coverage,
          'coverage': {'covered': 2, 'total': 4, 'minimum': 0},
        },
        {
          ...common,
          'mode': 'test',
          'status': 'failed',
          'target': {'name': 'single'},
        },
      ];
      for (final (id, row) in rows.indexed) {
        db.execute('INSERT INTO checks VALUES(?,?,?,?)', [
          '$id',
          key,
          jsonEncode({
            ...row,
            'key': key,
            'started': DateTime.now()
                .toUtc()
                .subtract(Duration(minutes: 1))
                .toIso8601String(),
            'changes': 0,
            'seconds': 2,
          }),
          'PRIVATE',
        ]);
      }
    } finally {
      db.close();
    }
    Future<RowData> row(String action, [RowData who = admin]) async =>
        (await panel.handle({
          'action': action,
        }, who))['rows'].firstWhere((e) => e['key'] == key);
    final quality = await row('quality');
    expect(quality['score'], 55);
    expect(quality['debt'].single['title'], 'Debt');
    expect(quality['findings']['warning'], 2);
    expect(jsonEncode(quality), isNot(contains('PRIVATE')));
    expect((await row('quality', viewer))['score'], isNull);
    await row('refresh');
    await panel.running;
    final status = await row('status');
    expect(status['github']['pulls'], 45);
    expect(status['checks']['test']['status'], 'passed');
    online = false;
    await row('refresh');
    await panel.running;
    final stale = await row('status', viewer);
    expect(stale['github']['status'], 'stale');
    expect(stale['github']['pulls'], 45);
    expect(stale['checks'], isEmpty);
    expect(stale['local'], isNull);
  });
  test(
    'setup probes require admin and never disclose paths or output',
    () async {
      final state = Directory.systemTemp.createTempSync('private-setup-');
      addTearDown(() => state.delete(recursive: true));
      final reports = Directory('${state.path}/runs')..createSync();
      final app = await Dashboard.open(
        Directory('../..'),
        state,
        reports: reports,
        gitHubView: GitHubView({}, [], {}),
      );
      addTearDown(app.close);
      await expectLater(
        app.setupCheck({'role': 'operator'}),
        throwsA(isA<Denied>()),
      );
      final info = await app.setupCheck({'role': 'admin'});
      expect(info['host'], 'server');
      expect(jsonEncode(info), isNot(contains(state.path)));
      for (final key in ['profile', 'board', 'reports']) {
        expect(info['checks'].firstWhere((c) => c['id'] == key)['state'], 'ok');
      }
      expect(
        state.listSync().where((e) => e.path.contains('.factory-probe-')),
        isEmpty,
      );
      reports.deleteSync();
      final next = await app.setupCheck({'role': 'admin'});
      expect(
        next['checks'].firstWhere((c) => c['id'] == 'reports')['state'],
        'optional',
      );
    },
  );

  test(
    'desktop setup and cache traversal are bounded and omit symlinks',
    () async {
      final state = Directory.systemTemp.createTempSync('setup-private-');
      addTearDown(() => state.delete(recursive: true));
      final folder = Directory('${state.path}/hosted')..createSync();
      File('${folder.path}/a').writeAsStringSync('abc');
      File('${folder.path}/b').writeAsStringSync('def');
      if (!Platform.isWindows)
        Link('${folder.path}/loop').createSync(state.path);
      expect(await cacheSize(folder), (6, true));
      expect((await cacheSize(folder, limit: 1)).$2, isFalse);
      final app = await Dashboard.open(
        Directory('../..'),
        state,
        desktopMode: true,
      );
      addTearDown(app.close);
      final info = await app.setupCheck({'role': 'admin'});
      expect(info['host'], 'windows');
      expect(
        info['checks'].map((e) => e['id']),
        containsAll(['checkout', 'git', 'backup', 'flutter', 'pubCache']),
      );
      expect(jsonEncode(info), isNot(contains(state.path)));
    },
  );
}
