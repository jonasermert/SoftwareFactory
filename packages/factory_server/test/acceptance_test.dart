import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  final root = Directory('../..');
  final fixture = jsonDecode(
    File('../../docs/contracts/acceptance.json').readAsStringSync(),
  );
  final sha = fixture['web']['current'] as String;
  final sample = fixture['web']['report'] as RowData;
  late Directory state;
  setUp(() {
    state = Directory.systemTemp.createTempSync('acceptance-');
    addTearDown(() => state.delete(recursive: true));
  });

  test('web summary never promotes missing tools, partial checks or obsolete heads', () {
    expect(acceptanceSummary(sample, sha), fixture['web']);
    for (final current in [null, 'b' * 40]) {
      final result = acceptanceSummary(sample, current);
      expect(result['accepted'], isFalse);
      expect(result['match'], current == null ? 'unknown' : 'stale');
    }
    for (final status in ['missing', 'failed', 'skipped']) {
      final report = jsonDecode(jsonEncode(sample));
      report['checks']['arm64']['status'] = status;
      final result = acceptanceSummary(report, sha);
      expect(result['accepted'], isFalse);
      expect(result['result'], status == 'failed' ? 'failed' : 'incomplete');
    }
    for (final edit in [
      {'clean': false},
      {
        'tools': {...sample['tools'] as RowData, 'docker': null},
      },
    ]) {
      expect(acceptanceSummary({...sample, ...edit}, sha)['accepted'], isFalse);
    }
  });

  test(
    'v2 requires Dart and Flutter, preserves v1 and rejects mixed toolchains',
    () {
      final tools = <String, dynamic>{
        for (final name in ['git', 'docker', 'buildx', 'playwright'])
          name: sample['tools'][name],
        'dart': '3.14.4',
        'flutter': '3.50.4',
      };
      final next = {
        ...sample,
        'schema': 'softwarefactory.web-acceptance.v2',
        'tools': tools,
      };
      expect(acceptanceSummary(next, sha)['accepted'], isTrue);
      expect(acceptanceSummary(next, 'b' * 40)['accepted'], isFalse);
      for (final key in ['flutter', 'dart', 'docker', 'playwright']) {
        expect(
          acceptanceSummary({
            ...next,
            'tools': {...tools, key: null},
          }, sha)['accepted'],
          isFalse,
        );
      }
      for (final invalid in [
        {...next, 'schema': sample['schema']},
        {...next, 'schema': 'softwarefactory.web-acceptance.v3'},
        {...next, 'tools': sample['tools']},
        {
          ...next,
          'tools': {...tools, 'npm': '1.0'},
        },
      ]) {
        expect(() => acceptanceSummary(invalid, sha), throwsA(anything));
      }
      expect(acceptanceSummary(sample, sha), fixture['web']);
    },
  );

  test('Python platform sequence, stale commits, VM, emulation, duplicate and failed rerun', () {
    final reports = fixture['reports'] as List;
    expect(platformOverview(state, sha)['pending'], hasLength(3));
    for (var i = 0; i < reports.length; i++) {
      final result = platformOverview(state, sha, reports[i]);
      expect(result['pending'], fixture['steps'][i]);
    }
    expect(platformOverview(state, sha), fixture['final']);
    expect(platformOverview(state, null)['pending'], hasLength(3));
    final db = sqlite3.open('${state.path}/platform-acceptance.sqlite3');
    try {
      expect(db.select('SELECT count(*) AS n FROM evidence').single['n'], 6);
    } finally {
      db.close();
    }
  });

  test('stored fractional retries supersede older passes without rewriting evidence', () {
    final valid = fixture['reports'][4] as RowData;
    final original = platformOverview(state, sha, valid);
    expect(original['pending'], isNot(contains('pi-arm64')));
    final failed = jsonDecode(jsonEncode(valid)) as RowData;
    failed['createdAt'] = '2025-01-01T10:00:00.001001Z';
    failed['checks']['persisted']['status'] = 'failed';
    // Earlier Dart builds accepted fractional timestamps. Seed those bytes
    // directly to check compatibility independently of today's import rules.
    final file = '${state.path}/platform-acceptance.sqlite3';
    final db = sqlite3.open(file);
    try {
      for (final report in [
        failed,
        {...valid, 'createdAt': '2025-01-01T10:00:00.001Z'},
      ]) {
        db.execute('INSERT INTO evidence VALUES (?,?)', [
          jsonEncode(report),
          report['createdAt'],
        ]);
      }
      final reopened = platformOverview(state, sha);
      expect(reopened['pending'], contains('pi-arm64'));
      expect(reopened['results'].single['createdAt'], failed['createdAt']);
      expect(reopened['results'].single['accepted'], isFalse);
      expect(
        () => platformOverview(state, sha, {
          ...valid,
          'createdAt': '2025-01-01T10:00:00.500Z',
        }),
        throwsFormatException,
      );
      expect(
        db.select('SELECT body FROM evidence ORDER BY rowid')[1]['body'],
        jsonEncode(failed),
      );
      expect(db.select('SELECT body FROM evidence'), hasLength(3));
      final recovered = platformOverview(state, sha, {
        ...valid,
        'createdAt': '2025-01-01T10:00:01Z',
      });
      expect(recovered['pending'], isNot(contains('pi-arm64')));
    } finally {
      db.close();
    }
  });

  test('a mismatched stored sort key cannot promote an older pass', () {
    platformOverview(state, sha, fixture['reports'][4]);
    final db = sqlite3.open('${state.path}/platform-acceptance.sqlite3');
    try {
      db.execute("UPDATE evidence SET stamp='2025-01-02T10:00:00Z'");
    } finally {
      db.close();
    }
    expect(() => platformOverview(state, sha), throwsFormatException);
  });

  test('reject malformed platform dates, unknown data and processing after failure', () {
    final valid = fixture['reports'][4] as RowData;
    for (final edit in [
      {'target': 'windows-amd64'},
      {'version': 'private'},
      {'token': 'secret'},
      {'mode': 'unknown'},
      {'commit': 'bad'},
      {'createdAt': '2025-02-31T10:00:00Z'},
      {'createdAt': '2999-01-01T10:00:00Z'},
      {'checks': {}},
      {
        'checks': {
          ...valid['checks'] as RowData,
          'login': {'status': 'failed', 'ms': 10},
        },
      },
    ]) {
      expect(
        () => platformOverview(state, sha, {...valid, ...edit}),
        throwsFormatException,
      );
    }
    expect(platformOverview(state, sha)['results'], isEmpty);
    final stopped = jsonDecode(jsonEncode(valid));
    stopped['checks']['statusAfter']['status'] = 'failed';
    stopped['checks']['persisted'] = {'status': 'skipped', 'ms': 0};
    expect(
      platformOverview(state, sha, stopped)['results'].single['passed'],
      isFalse,
    );
  });

  test('scoped, atomic import and matrix separate hosted, hardware and local claims', () async {
    final app = await Dashboard.open(root, state);
    addTearDown(app.close);
    const admin = <String, dynamic>{'name': 'writer', 'role': 'admin'};
    Future<RowData> store(RowData report) =>
        app.acceptance({'action': 'importAcceptance', 'report': report}, admin);
    for (final role in ['operator', 'viewer', 'developer']) {
      for (final request in [
        {'action': 'acceptance'},
        {'action': 'importAcceptance', 'report': sample},
      ]) {
        await expectLater(
          app.acceptance(request, {'role': role}),
          throwsA(isA<Denied>()),
        );
      }
    }
    expect((await store(sample))['report'], sample);
    for (final edit in [
      {'commit': 'bad'},
      {'schema': 'invalid'},
      {'checks': {}},
      {'accepted': true},
      {'clean': 1},
      {
        'checks': {
          ...sample['checks'] as RowData,
          'http': {'status': 'passed', 'reason': 'OK', 'seconds': double.nan},
        },
      },
      {'createdAt': '2024-02-31T00:00:00Z'},
      {
        'checks': {
          ...sample['checks'] as RowData,
          'build': {'seconds': 1, 'reason': 'unsafe\n', 'status': 'passed'},
        },
      },
    ]) {
      expect(
        (await store({...sample, ...edit}))['error'],
        'Invalid acceptance report',
      );
    }
    expect(
      (await app.acceptance({'action': 'acceptance'}, admin))['report'],
      sample,
    );
    final result = await store(fixture['reports'][4]);
    expect(result['report'], sample);
    expect(result['platforms']['results'].single['accepted'], isFalse);
    final cards =
        (await app.operations.handle({
              'page': 'evidence_matrix',
              'project': 'softwarefactory',
            }, () async => admin))['cards']
            as List;
    final report = jsonDecode(
      cards.firstWhere((row) => row['title'] == sha)['export'],
    );
    expect(report['open'], hasLength(6));
    expect(report['open'], contains('browser · unknown · chromium · github'));
    expect(report['rows'], hasLength(8));
    expect(
      cards.any((row) => row['url']?.contains('actions/runs') == true),
      isTrue,
    );
  });

  test('packaged revision is strictly validated', () async {
    final file = File('${state.path}/factory-commit.txt');
    file.writeAsStringSync('$sha\n');
    expect(await installedRevision(state), sha);
    file.writeAsStringSync('invalid');
    expect(await installedRevision(state), isNull);
  });

  test('desktop rechecks the installed revision after an upgrade', () async {
    final installed = Directory('${state.path}/installed');
    final profile = Directory('${state.path}/profile');
    for (final name in [
      'config/projects.yaml',
      'config/github_ids.json',
      'config/settings.yaml',
      'factory/factory.yaml',
    ]) {
      final dest = File('${installed.path}/$name');
      dest.parent.createSync(recursive: true);
      File('${root.path}/$name').copySync(dest.path);
    }
    Directory('${installed.path}/factory/workers').createSync();
    final version = File('${installed.path}/factory-commit.txt')
      ..writeAsStringSync(sha);
    final app = await Dashboard.open(installed, profile, desktopMode: true);
    addTearDown(app.close);
    final client = DesktopSession(app);
    Future<Map> send(String path, Map data) async {
      final result = await client.dispatch(
        jsonEncode({'path': path, 'body': jsonEncode(data)}),
      );
      expect(result['status'], 200);
      return result['body'];
    }

    await send('setup', {
      'name': 'admin',
      'password': 'disposable-test-password',
    });
    final saved = await send('overview', {
      'action': 'importAcceptance',
      'report': sample,
    });
    expect(saved['accepted'], true);
    version.writeAsStringSync('b' * 40);
    final next = await send('overview', {'action': 'acceptance'});
    expect(next['match'], 'stale');
    expect(next['accepted'], false);
    expect(next['report'], sample);
    version.writeAsStringSync('invalid');
    final unknown = await send('overview', {'action': 'acceptance'});
    expect(unknown['match'], 'unknown');
    expect(unknown['accepted'], false);
  });
}
