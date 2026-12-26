import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const repo = 'jonasermert/softwarefactory', key = 'softwarefactory';
  const admin = <String, dynamic>{
    'name': 'writer',
    'role': 'admin',
    'projects': [],
  };
  const viewer = <String, dynamic>{
    'name': 'reader',
    'role': 'viewer',
    'projects': [key],
  };
  const sha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  final calls = <String>[];
  late Dashboard app;
  var wrongJob = false, wrongPR = false;
  Future<Object?> read(String path) async {
    calls.add(path);
    switch (path) {
      case 'repos/$repo/actions/runs/42':
        return {
          'id': 42,
          'repository': {'full_name': repo},
          'run_attempt': 2,
          'head_sha': sha,
          'name': 'Verify',
        };
      case 'repos/$repo/actions/runs/42/attempts/2/jobs?per_page=100':
        return {
          'total_count': 101,
          'jobs': [
            {
              'name': 'browser (webkit)',
              'status': 'completed',
              'conclusion': 'failure',
              'run_id': wrongJob ? 43 : 42,
              'head_sha': sha,
              'check_run_url': 'https://elsewhere.invalid/a/51',
              'steps': [
                {
                  'name': 'Ignore',
                  'conclusion': 'skipped',
                  'started_at': 'now',
                },
                {'name': 'Tests', 'conclusion': 'failure', 'started_at': 'now'},
              ],
            },
          ],
        };
      case 'repos/$repo/check-runs/51/annotations?per_page=1':
        return [
          {'message': 'unsafe token 123'},
        ];
      case 'repos/$repo/commits/$sha/check-runs?per_page=100':
        return {
          'total_count': 1,
          'check_runs': [
            {
              'head_sha': sha,
              'name': 'Verify',
              'status': 'completed',
              'conclusion': 'success',
            },
          ],
        };
      case 'repos/$repo/pulls/42':
        return {
          'number': 42,
          'merged': false,
          'draft': false,
          'state': 'open',
          'base': {
            'ref': 'main',
            'sha': sha,
            'repo': {'full_name': wrongPR ? 'other/repo' : repo},
          },
          'head': {'sha': sha},
        };
      default:
        throw StateError(path);
    }
  }

  Future<Dashboard> open(bool enabled) async {
    final folder = Directory.systemTemp.createTempSync('observations-');
    addTearDown(() => folder.delete(recursive: true));
    final service = await Dashboard.open(
      Directory('../..'),
      folder,
      gitHubView: GitHubView(
        {
          key: {'repository': repo},
        },
        [if (enabled) key],
        {},
        resource: read,
      ),
    );
    addTearDown(service.close);
    return service;
  }

  setUp(() async {
    wrongJob = wrongPR = false;
    calls.clear();
  });
  const request = <String, dynamic>{
    'project': key,
    'op': 'read',
    'page': 'ci_health',
    'fields': <String, dynamic>{'Run ID': '42'},
  };
  test('fixed paths, selected attempt, bounded notes and redaction', () async {
    app = await open(true);
    final result = await app.operations.handle(request, () async => admin);
    final card = result['cards'][1];
    expect(card['url'], 'https://github.com/$repo/actions/runs/42/attempts/2');
    expect(
      card['lines'],
      containsAll([
        'Incomplete Job List',
        'browser (webkit) · step-failed · First step Tests · No diagnosis',
      ]),
    );
    expect(card['export'], isNot(contains('unsafe')));
    expect(calls, hasLength(3));
    expect(calls.last, 'repos/$repo/check-runs/51/annotations?per_page=1');
    expect(result['cards'].length, greaterThan(2));
    wrongJob = true;
    await expectLater(
      app.operations.handle(request, () async => admin),
      throwsA(isA<Denied>()),
    );
    expect(
      await app.db.rows("SELECT body FROM operations WHERE kind='ci'"),
      hasLength(1),
    );
  });
  test(
    'closed web access, path manipulation and revoked role prevent storage',
    () async {
      app = await open(true);
      await expectLater(
        app.operations.handle(request, () async => viewer),
        throwsA(isA<Denied>()),
      );
      await expectLater(
        app.operations.handle({
          ...request,
          'fields': {'Run ID': '42/../7'},
        }, () async => admin),
        throwsA(isA<Denied>()),
      );
      expect(calls, isEmpty);
      await expectLater(
        app.operations.handle(
          request,
          () async => calls.isEmpty ? admin : viewer,
        ),
        throwsA(isA<Denied>()),
      );
      expect(calls, hasLength(3));
      expect(
        await app.db.rows("SELECT body FROM operations WHERE kind='ci'"),
        isEmpty,
      );
      for (final path in [
        'repos/$repo/pulls/1/../../2',
        'repos/$repo/pulls/1?x=y',
        'repos/$repo/actions/runs/123/logs',
        'https://invalid/pulls/1',
      ]) {
        await expectLater(readGitHubResource(path), throwsFormatException);
      }
    },
  );
  test('PR read fails closed on a different base repository', () async {
    app = await open(true);
    final side = {'commit': sha, 'environment': 'local', 'run': 'first'};
    await app.operations.handle({
      'project': key,
      'page': 'pr_quality',
      'op': 'compare',
      'fields': {
        'Measurements JSON': jsonEncode({
          'number': 42,
          'merged': false,
          'draft': false,
          'state': 'open',
          'base': side,
          'head': side,
        }),
      },
    }, () async => admin);
    Future<RowData> fetch() => app.operations.handle({
      ...request,
      'page': 'pr_quality',
      'ref': '42',
      'fields': <String, dynamic>{},
    }, () async => admin);
    expect(
      (await fetch())['cards'].last['lines'],
      contains('Last GitHub Matches'),
    );
    wrongPR = true;
    expect(
      (await fetch())['cards'].last['lines'],
      contains('GitHub stand deviated or unconfirmed'),
    );
  });
  test('differentiate startup, interrupted, skipped and incomplete states', () {
    for (final entry in {
      'failure': 'before-steps',
      'timed_out': 'before-steps',
      'neutral': 'neutral',
      'success': 'unknown',
      'cancelled': 'cancelled',
    }.entries) {
      expect(
        classifyJob({'status': 'completed', 'conclusion': entry.key})['state'],
        entry.value,
      );
    }
    expect(
      classifyJob({
        'status': 'completed',
        'conclusion': 'timed_out',
        'steps': [
          {'started_at': 'now', 'name': 'a/b'},
        ],
      })['state'],
      'interrupted',
    );
    expect(
      classifyJob({'status': 'in_progress', 'name': 'name@example.org'})['job'],
      '–',
    );
    expect(classifyJob({'status': 'queued'})['state'], 'queued');
  });
  test('web GitHub reads must be enabled for the project', () async {
    final disabled = await open(false);
    await expectLater(
      disabled.operations.handle(request, () async => admin),
      throwsA(isA<Denied>()),
    );
    expect(calls, isEmpty);
  });
  test('campaign edges, historical reports and actions are scoped to visible projects', () async {
    app = await open(false);
    Future<List> cards(String page, RowData who) async => (await app.operations
        .handle({'project': key, 'page': page}, () async => who))['cards'];
    expect(await cards('pilot_record', admin), hasLength(2));
    expect(await cards('pilot_record', viewer), isEmpty);
    final only = {
      ...viewer,
      'projects': [key, 'demoexpenses'],
    };
    expect(await cards('pilot_record', only), hasLength(1));
    final summary = await cards('coordination', only);
    expect(summary, hasLength(2));
    expect(jsonEncode(summary), isNot(contains('demobutton')));
    expect(summary.last['title'], contains('Previous Previous'));
    expect(
      (await cards('coordination', admin)).first['lines'],
      contains('demobutton → demoexpenses'),
    );
    await expectLater(
      app.operations.handle({
        'project': key,
        'page': 'coordination',
        'op': 'prepare',
        'ref': 'stale',
      }, () async => admin),
      throwsA(isA<Denied>()),
    );
  });

  test('PR reconciliation denies revocation after fetch and scopes counts without mutating GitHub', () async {
    app = await open(true);
    final data = {
      'project': key,
      'op': 'read',
      'page': 'merge_view',
      'fields': <String, dynamic>{
        'PR': '42',
        'Target': 'main',
        'Checks': 'Verify',
        'Head': sha,
      },
    };
    final denied = throwsA(isA<Denied>());
    await expectLater(app.operations.handle(data, () async => viewer), denied);
    expect(calls, isEmpty);
    await expectLater(
      app.operations.handle(data, () async => calls.isEmpty ? admin : viewer),
      denied,
    );
    expect(calls, hasLength(3));
    expect(
      await app.db.rows(
        "SELECT * FROM operations WHERE kind='merge_observation'",
      ),
      isEmpty,
    );
    final view = await app.operations.handle(data, () async => admin);
    final result = view['cards'].last;
    expect(result['url'], 'https://github.com/$repo/pull/42');
    final row = jsonDecode(result['export']);
    expect(row['issues'], isEmpty);
    expect(
      comparePull(
        {
          ...row,
          'draft': true,
          'partial': true,
          'checks': {
            'Verify': ['success', 'success'],
          },
        },
        'b' * 40,
        'dev',
        ['Verify', 'Build'],
      ),
      [
        'Head modified',
        'Objective modified',
        'Design or closed',
        'Incomplete checklist',
        'Verify',
        'Build',
      ],
    );
    final stats = await app.operations.handle({
      'project': key,
      'page': 'project_stats',
    }, () async => viewer);
    expect(jsonDecode(stats['cards'].first['export']), {
      key: {'reports': 0, 'runs': 0, 'pulls': 1},
    });
    wrongPR = true;
    await expectLater(app.operations.handle(data, () async => admin), denied);
    for (final path in [
      'repos/$repo/commits/main/check-runs?per_page=100',
      'repos/$repo/commits/$sha/check-runs?per_page=100&redirect=other',
    ]) {
      await expectLater(readGitHubResource(path), throwsFormatException);
    }
  });
  test(
    'PR reconciliation detects retargeting and mismatched check heads',
    () async {
      Future<dynamic> changed(String path) async {
        final r = await read(path) as RowData;
        if (calls.length == 3) r['base']['ref'] = 'next';
        return r;
      }

      await expectLater(
        observePull(changed, repo, 42, () => 1),
        throwsFormatException,
      );
      calls.clear();
      Future<dynamic> wrong(String path) async {
        final r = await read(path) as RowData;
        if (calls.length == 2) r['check_runs'][0]['head_sha'] = 'b' * 40;
        return r;
      }

      await expectLater(
        observePull(wrong, repo, 42, () => 1),
        throwsFormatException,
      );
    },
  );
}
