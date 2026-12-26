import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_quality/factory_quality.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  late Directory state;
  late Dashboard app;
  late Pilot pilot;
  late File manifest;
  late List<RowData> items;
  late Map<String, RowData> pulls;
  late double now;
  const operator = {
    'name': 'ops',
    'role': 'operator',
    'projects': ['demobutton', 'demoexpenses'],
  };
  setUp(() async {
    state = Directory.systemTemp.createTempSync('campaign-');
    addTearDown(() => state.delete(recursive: true));
    app = await Dashboard.open(Directory('../..'), state);
    addTearDown(app.close);
    now = 1700000000.5;
    pilot = Pilot(app, clock: () => now);
    manifest = File('../../campaigns/regression-pilot.yaml')
        .copySync('${state.path}/plan.yaml');
    items = pilot.campaign.plan(manifest);
    pulls = {
      for (final item in items)
        item['project']: {
          'url': 'https://github.com/${item["repository"]}/pull/${item["pr"]}',
          'number': item['pr'],
          'state': 'OPEN',
          'isDraft': true,
          'isCrossRepository': false,
          'baseRefName': item['base'],
          'headRefName': item['branch'],
          'headRefOid': item['spec'],
          'commits': [
            {'oid': item['spec']},
          ],
          'files': [
            {'path': 'docs/specs/regression-pilot.md'},
          ],
          'body': 'Refs #${item["issue"]}',
          'author': {'login': 'dev'},
          'reviews': [],
        },
    };
  });

  Future<RowData> refresh() =>
      pilot.refresh(manifest, reader: (item) async => pulls[item['project']]!);
  Future<RowData> decide(RowData view, int index) {
    final item = view['projects'][index];
    return pilot.panel({
      'project': item['project'],
      'action': item['action'],
      'revision': view['revision'],
      'reason': 'Manually checked',
      'verdict': 'approve',
    }, () async => operator);
  }

  RowData implement(int index, {String author = 'independent'}) {
    final item = items[index], head = '${index + 1}' * 40;
    final pr = pulls[item['project']]!;
    pr.addAll({
      'isDraft': false,
      'headRefOid': head,
      'reviews': [
        {
          'author': {'login': author},
          'state': 'APPROVED',
          'commit': {'oid': head},
        },
      ],
    });
    final report = {
      'head': head,
      'project': item['project'],
      'repository': item['repository'],
      'status': 'passed',
      'coverage': {'passed': true, 'covered': 7, 'total': 10, 'minimum': 0},
      'steps': [
        for (final cmd in profilePlan(app.board.projects[item['project']]!))
          {
            'argv': cmd.argv,
            'cwd': cmd.cwd,
            'exit_code': 0,
            'status': 'passed',
          },
      ],
    };
    File('${state.path}/${item["report"]}')
        .writeAsStringSync(jsonEncode(report));
    return pr;
  }

  test(
    'implementation needs an approved spec, matching issue and target',
    () async {
      final pr = implement(0);
      expect((await refresh())['projects'].first['status'], 'spec-unapproved');
      pr['body'] = 'Refs #999';
      expect((await refresh())['projects'].first['status'], 'issue-required');
      pr['baseRefName'] = 'wrong';
      expect((await refresh())['projects'].first['status'], 'wrong-target');
    },
  );

  test(
    'revision and role protect the pilot decision and audit entry',
    () async {
      final spec = await refresh();
      final request = {
        'action': 'spec',
        'project': items.first['project'],
        'revision': spec['revision'],
        'verdict': 'revise',
        'reason': 'Repeat the review',
      };
      await expectLater(
        pilot.panel(request, () async => {...operator, 'role': 'developer'}),
        throwsA(isA<Denied>()),
      );
      final revised = await pilot.panel(request, () async => operator);
      expect(revised['projects'].first['status'], 'revise');
      await expectLater(
        pilot.panel(request, () async => operator),
        throwsA(isA<Denied>().having((e) => e.status, 'stale', 409)),
      );
      final rows = await app.db.rows(
        "SELECT action FROM audit WHERE action LIKE 'pilot.%'",
      );
      expect(rows.map((row) => row['action']), ['pilot.spec.revise']);
    },
  );

  test(
    'new report bytes and commit drift invalidate pilot decisions',
    () async {
      await decide(await refresh(), 0);
      final pr = implement(0, author: 'dev');
      expect((await refresh())['projects'].first['status'], 'review-required');
      final review = pr['reviews'].first;
      review['author']['login'] = 'reviewer';
      await decide(await refresh(), 0);
      final report = File('${state.path}/${items.first["report"]}');
      final data = jsonDecode(report.readAsStringSync());
      report.writeAsStringSync(jsonEncode({...data, 'extra': true}));
      expect((await refresh())['projects'].first['action'], 'accept');
      pr['headRefOid'] = 'e' * 40;
      expect((await refresh())['projects'].first['status'], 'review-required');
      review['commit']['oid'] = pr['headRefOid'];
      expect((await refresh())['projects'].first['status'], 'report-required');
      expect(await pilot.releaseProof(manifest), isNull);
    },
  );

  test(
    'blank reasons and unavailable targets never authorize a pilot',
    () async {
      final spec = await refresh();
      await expectLater(
        pilot.panel({
          'action': 'spec',
          'project': items.first['project'],
          'revision': spec['revision'],
          'verdict': 'approve',
          'reason': ' ',
        }, () async => operator),
        throwsFormatException,
      );
      pulls.clear();
      final view = await refresh();
      expect(view['projects'].first['status'], 'unavailable');
      expect(view['complete'], isFalse);
      expect(await pilot.releaseProof(manifest), isNull);
    },
  );

  test('replay Python contract across both specs, reviews, merges and proof expiry', () async {
    final expected = jsonDecode(
      File('../../docs/contracts/pilot.json').readAsStringSync(),
    );
    for (final i in [0, 1]) {
      final spec = await refresh();
      expect(spec, expected[2 * i]);
      await decide(spec, i);
      await expectLater(
        decide(spec, i),
        throwsA(isA<Denied>().having((e) => e.status, 'stale', 409)),
      );
      final pr = implement(i);
      final approval = await refresh();
      expect(approval, expected[2 * i + 1]);
      expect(
        (await decide(approval, i))['projects'][i]['status'],
        'awaiting-merge',
      );
      pr.addAll({
        'state': 'MERGED',
        'mergedAt': DateTime.fromMillisecondsSinceEpoch(
          (1700000010 + i) * 1000,
          isUtc: true,
        ).toIso8601String(),
      });
    }
    final result = await refresh();
    expect(result, expected.last);
    expect(await pilot.releaseProof(manifest), result['evidence']);
    expect(
      await app.db.rows("SELECT id FROM audit WHERE action LIKE 'pilot.%'"),
      hasLength(4),
    );
    pulls['demoexpenses']!['mergedAt'] = '2020-01-01T00:00:00Z';
    expect((await refresh())['projects'][1]['status'], 'order-violation');
    expect(await pilot.releaseProof(manifest), isNull);
    pulls['demoexpenses']!['mergedAt'] = '2023-11-14T22:13:31.000Z';
    await refresh();
    now += 3600;
    expect(await pilot.releaseProof(manifest), isNull);
    final expired = await pilot.panel({'action': 'list'}, () async => operator);
    expect(expired['projects'].first['status'], 'expired');
  });

  test(
    'pilot coverage keeps the reference percentage for half cents',
    () async {
      final pr = implement(0);
      final item = items.first;
      final file = File('${state.path}/${item["report"]}');
      final report = jsonDecode(file.readAsStringSync());
      report['coverage'].addAll({'covered': 1, 'total': 32});
      file.writeAsStringSync(jsonEncode(report));
      final row = await pilot.observe(item, state, (_) async => pr);
      expect(row['status'], 'ready-for-human');
      expect(row['coverage'], 3.12);
    },
  );

  test(
    'deny out-of-scope users, author and bot reviews and premature merges',
    () async {
      final view = await refresh();
      await expectLater(
        pilot.panel(
          {'action': 'list'},
          () async => {
            ...operator,
            'projects': ['demobutton'],
          },
        ),
        throwsA(isA<Denied>()),
      );
      await decide(view, 0);
      for (final author in ['DEV', 'helper[bot]']) {
        implement(0, author: author);
        expect(
          (await refresh())['projects'].first['status'],
          'review-required',
        );
      }
      implement(0)
          .addAll({'state': 'MERGED', 'mergedAt': '2023-11-14T22:13:30Z'});
      expect((await refresh())['projects'].first['status'], 'premature-merge');
      expect(await pilot.releaseProof(manifest), isNull);
    },
  );

  test(
    'wrong targets, cycles, predecessor order and report traversal',
    () async {
      final campaign = pilot.campaign;
      final pr = implement(1)..['state'] = 'MERGED';
      Future<RowData> status() => campaign.status(
        items,
        state,
        reader: (i) async => pulls[i['project']]!,
      );
      expect((await status())['demoexpenses']['status'], 'order-violation');
      pr['baseRefName'] = 'other';
      expect((await status())['demoexpenses']['status'], 'wrong-target');
      items.last['report'] = '../outside';
      await expectLater(status(), throwsFormatException);
      final source = manifest.readAsStringSync();
      for (final target in [
        'unknown',
        'demoexpenses',
        'demobutton',
        'demoexpenses, demoexpenses',
      ]) {
        manifest.writeAsStringSync(
          source.replaceFirst('after: []', 'after: [$target]'),
        );
        expect(() => campaign.plan(manifest), throwsFormatException);
      }
    },
  );

  test(
    'prepare a new worktree and refuse existing or in-tree targets',
    () async {
      final dir = Directory('${state.path}/checkout')..createSync();
      Future<String> git(List<String> args) => checkoutGit(dir, [
        '-c',
        'user.name=Testing',
        '-c',
        'user.email=test@example.invalid',
        ...args,
      ]);
      await git(['init', '-b', 'master']);
      await git(['config', 'core.autocrlf', 'false']);
      await git([
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/demobutton.git',
      ]);
      for (final name in [
        'lib/demo_button.dart',
        'example/pubspec.yaml',
        'example/lib/main.dart',
      ]) {
        File('${dir.path}/$name').createSync(recursive: true);
      }
      File('${dir.path}/pubspec.yaml').writeAsStringSync(
        'name: demo_button\ndependencies:\n  flutter: {sdk: flutter}\n',
      );
      await git(['add', '.']);
      await git(['commit', '-qm', 'base']);
      final out = Directory('${state.path}/stage');
      final campaign = pilot.campaign;
      await expectLater(
        campaign.stage(items.first, dir, Directory('${dir.path}/stage')),
        throwsFormatException,
      );
      final result = await campaign.stage(items.first, dir, out);
      expect(result['base_sha'], await git(['rev-parse', 'HEAD']));
      expect(
        File(result['spec']).readAsStringSync(),
        campaign.spec(items.first),
      );
      expect(await git(['status', '--porcelain']), '');
      await expectLater(
        campaign.stage(items.first, dir, out),
        throwsFormatException,
      );
    },
  );
  test(
    'bindings include predecessor status and are limited to visible projects',
    () async {
      final a = items.first['project'] as String,
          b = items.last['project'] as String;
      final graph = [
        ...items,
        <String, dynamic>{...items.last, 'project': 'other'},
      ];
      final heads = {a: 'a', b: 'b', 'other': 'x'};
      final rows = {
        for (final e in heads.entries)
          e.key: <String, dynamic>{'head': e.value, 'status': 'accepted'},
      };
      final allowed = heads.keys.toSet();
      Future<List<(RowData, String?, String, String)>> evaluate() =>
          campaignProgress(graph, rows, allowed, (key) async {
            expect(allowed, contains(key));
            return heads[key];
          }).toList();
      final known = await evaluate();
      expect(known.map((row) => row.$3), everyElement('accepted'));
      // Recorded from scripts.coordination.evaluate on 4c34a7d.
      expect(known.map((row) => row.$4), [
        'f16f1956ae7904a6b75bf11aaf2289946653e34d8c15a5ee2d0fc152e92ef703',
        'a4f3d90b635f388d998bee0e3dacebdbae255ab4e045fcb11448ff811a4f5e0f',
        '8b252b16b49b59f45a1babbf0ff2489cf0a0828cd23ed8a1971bf0336aa7c111',
      ]);
      heads[a] = 'new';
      expect((await evaluate()).last.$3, 'Waiting for predecessors');
      rows[a]!['head'] = 'new';
      expect((await evaluate()).last.$4, isNot(known.last.$4));
      allowed
        ..clear()
        ..add(b);
      expect(
        (await evaluate()).single.$3,
        'Previous Previous post not released',
      );
    },
  );

  test(
    'observations defer successors on stale, spec-only and missing evidence',
    () {
      final rows = [
        for (final item in items)
          <String, dynamic>{
            ...item,
            'head': item['spec'],
            'reviews': 1,
            'worker': true,
            'regression': true,
          },
      ];
      List<List<String>> issues() =>
          pilotObservations(items, rows).map((entry) => entry.$3).toList();
      expect(issues(), everyElement(isEmpty));
      rows.first['head'] = 'a' * 40;
      expect(issues().last, contains('Previous Previous posts not taken down'));
      rows.first
        ..['head'] = items.first['spec']
        ..['merged'] = true;
      expect(issues().first, contains('Only specification merged'));
      rows.removeAt(0);
      expect(issues().first, contains('Independent review is missing'));
      expect(issues().last, contains('Previous Previous posts not taken down'));
    },
  );
}
