import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart' show orderHash;
import 'package:factory_reports/factory_reports.dart'
    show reportGroups, reportDescriptions;
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

/// Compare decoded JSON, preserving list order, text, fixed inputs, evidence
/// hashes, commit bindings, links, defaults and permissions. Variable measurements include
/// times, free bytes and the host toolchain profile.
void canonicalExports(String name, List cards) {
  for (final card in cards) {
    if (!card.containsKey('export')) continue;
    dynamic data;
    try {
      data = jsonDecode(card['export']);
    } on FormatException {
      continue;
    }
    if (name == 'environment_diff') {
      expect(
        data['os'],
        Platform.isWindows
            ? 'Windows'
            : Platform.isMacOS
            ? 'Darwin'
            : 'Linux',
      );
      expect(data['arch'], isNotEmpty);
      expect(data['locks'], isEmpty);
      expect(data['sha256'], evidenceDigest(data, 'sha256'));
      final tools = data['tools'] as Map;
      expect(tools, contains('git'));
      for (final entry in tools.entries) {
        expect(
          entry.key,
          isIn(['python', 'frameworkVersion', 'dartSdkVersion', 'git']),
        );
        expect(entry.value, matches(RegExp(r'^[0-9][0-9a-zA-Z.+-]{0,60}$')));
      }
      expect(card['lines'], [
        data['sha256'],
        'os · ${data['os']}',
        'arch · ${data['arch']}',
        'schema · ${data['schema']}',
        for (final e in tools.entries) 'tools.${e.key} · ${e.value}',
      ]);
      data.addAll({
        'os': '<host>',
        'arch': '<architecture>',
        'sha256': '<verified>',
        'tools': {},
      });
      card['lines'] = [
        '<verified>',
        'os · <host>',
        'arch · <architecture>',
        card['lines'][3],
      ];
    }
    if (name == 'p93') {
      expect(data['time'], isPositive);
      expect(
        card['lines'][0],
        matches(RegExp(r'^\d+ Byte free · 0 Byte erasable · \d+$')),
      );
      expect(card['lines'][0], endsWith(' · ${data['time']}'));
      data['time'] = 0;
      card['lines'][0] = '0 Byte free · 0 Byte erasable · 0';
    } else if (name.startsWith('reports') &&
        data is Map &&
        data.containsKey('at')) {
      expect(data['at'], isPositive);
      data['at'] = 0;
    } else if (name == 'phase_review' || name == 'phase_overview') {
      expect(data['asOf'], isPositive);
      data['asOf'] = 0;
    }
    card['export'] = data;
  }
}

void main() {
  test('all Python operations pages, action and report contracts in navigation order', () async {
    final expected = jsonDecode(
      File('test/fixtures/operations.json').readAsStringSync(),
    );
    final state = Directory.systemTemp.createTempSync('factory-operations-');
    addTearDown(() => state.delete(recursive: true));
    final repo = Directory('${state.path}/repo')..createSync();
    Future<String> git(List<String> args) async {
      final r = await Process.run(
        'git',
        [
          '-c',
          'user.name=Test',
          '-c',
          'user.email=test@example.invalid',
          '-c',
          'commit.gpgsign=false',
          ...args,
        ],
        workingDirectory: repo.path,
        environment: {
          'GIT_AUTHOR_DATE': '2026-03-01T00:00:00+00:00',
          'GIT_COMMITTER_DATE': '2026-03-01T00:00:00+00:00',
          'GIT_AUTHOR_NAME': 'Test',
          'GIT_COMMITTER_NAME': 'Test',
          'GIT_AUTHOR_EMAIL': 'test@example.invalid',
          'GIT_COMMITTER_EMAIL': 'test@example.invalid',
        },
      );
      expect(r.exitCode, 0, reason: r.stderr as String);
      return (r.stdout as String).trim();
    }

    await git(['init', '-b', 'main']);
    await git([
      'remote',
      'add',
      'origin',
      'https://github.com/jonasermert/softwarefactory.git',
    ]);
    await git(['commit', '--allow-empty', '-m', 'fixture']);
    expect(await git(['rev-parse', 'HEAD']), expected['head']);
    const key = 'softwarefactory';
    File('${state.path}/checkouts.json')
        .writeAsStringSync(jsonEncode({key: repo.path}));
    final app = await Dashboard.open(
      Directory('../..'),
      state,
      desktopMode: true,
    );
    addTearDown(app.close);
    const account = <String, dynamic>{
      'name': 'admin',
      'sid': 1,
      'role': 'admin',
      'projects': [],
    };
    await app.db.customStatement(
      "INSERT INTO accounts VALUES('admin','admin','admin','[]',1,X'00',X'00')",
    );
    await app.db.write(
      () => app.board.change({
        'project': key,
        'title': r'Do not run $(touch nope)',
        'description': 'Local',
      }, account),
    );
    Future<RowData> visit(String page, RowData user) => app.operations.handle({
      'action': 'operations',
      'page': page,
      'project': key,
    }, () async => user);
    Future<RowData> choose(String project, List<String> scope) =>
        app.operations.handle({
          'action': 'operations',
          'project': project,
        }, () async => {...account, 'role': 'viewer', 'projects': scope});
    expect((await choose('', [key]))['project'], key);
    await expectLater(choose('', []), throwsA(isA<Denied>()));
    await expectLater(choose('unknown', [key]), throwsA(isA<Denied>()));
    final Map sections = expected['sections'];
    expect(sections, hasLength(103));
    final start = await visit('queue', account);
    final everyday = sections.keys
        .where((k) => !(start['experiments'] as List).contains(k))
        .toList();
    expect(sections.keys, containsAll(start['experiments']));
    expect(everyday, containsAll(['queue', 'budgets', 'machines', 'p90']));
    expect(everyday, hasLength(lessThan(35)));
    expect(everyday.where((k) => k.startsWith('lab')), isEmpty);
    final navigation = (await visit('p71', account))['sections'] as Map;
    for (var phase = 71; phase <= 200; phase++) {
      if (phase <= 100) {
        expect(navigation['p$phase'], startsWith('$phase · '));
      } else {
        final group = 'reports${(phase - 101) ~/ 10}';
        expect(reportDescriptions[phase]?.title, isNotEmpty);
        expect(reportGroups[group], isNotEmpty);
        expect(navigation[group], reportGroups[group]);
      }
    }
    final mismatches = <String>[];
    for (final page in sections.keys) {
      final result = await visit(page, account);
      expect(result['project'], key);
      expect(result['sections'], sections);
      expect((result['sections'] as Map).keys, orderedEquals(sections.keys));
      expect(result['notice'], '');
      expect(result['cursor'], 0);
      canonicalExports(page, result['cards']);
      if (orderHash(result['cards']) != expected['cards'][page])
        mismatches.add(page);
    }
    expect(
      mismatches,
      isEmpty,
      reason: 'Pages differ from the Python fixtures',
    );
    for (final role in ['operator', 'viewer']) {
      final data = await visit('queue', {
        ...account,
        'role': role,
        'projects': [key],
      });
      expect(data['projects'], [key]);
      expect(
        (data['sections'] as Map).keys,
        orderedEquals(
          sections.keys.where(
            (name) =>
                !['pairing', 'stable_gate', 'artifact_proof'].contains(name),
          ),
        ),
      );
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
