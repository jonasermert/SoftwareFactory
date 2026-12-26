import 'package:crypto/crypto.dart' show sha256;
import 'package:factory_core/factory_core.dart' show orderHash;
import 'package:factory_reports/factory_reports.dart'
    show acceptancePacks, evaluateTrial, phaseAge;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  const key = 'softwarefactory';
  const user = <String, dynamic>{
    'name': 'writer',
    'sid': 1,
    'role': 'admin',
    'projects': [],
  };
  const operator = <String, dynamic>{
    'name': 'other',
    'sid': 2,
    'role': 'operator',
    'projects': [key],
  };
  final denied = throwsA(isA<Denied>());
  late Directory state, checkout;
  late Dashboard app;
  late String head;
  Future<String> git(List<String> args) async {
    final result = await Process.run('git', ['-C', checkout.path, ...args]);
    expect(result.exitCode, 0, reason: result.stderr);
    return result.stdout.toString().trim();
  }

  Future<void> commit() async {
    await git(['add', '.']);
    await git([
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.invalid',
      'commit',
      '--allow-empty',
      '-m',
      'fixture',
    ]);
    head = await git(['rev-parse', 'HEAD']);
  }

  setUp(() async {
    state = Directory.systemTemp.createTempSync('extensions ');
    addTearDown(() => state.delete(recursive: true));
    checkout = Directory('${state.path}/repo')..createSync();
    await git(['init', '-b', 'main']);
    await git([
      'remote',
      'add',
      'origin',
      'https://github.com/jonasermert/softwarefactory.git',
    ]);
    File('${checkout.path}/integration_test/example_test.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('void main(){}');
    await commit();
    File('${state.path}/checkouts.json')
        .writeAsStringSync(jsonEncode({key: checkout.path}));
    app = await Dashboard.open(Directory('../..'), state, desktopMode: true);
    addTearDown(app.close);
  });
  Future<List<RowData>> panel(
    String page, {
    String op = '',
    String ref = '',
    RowData values = const {},
    RowData who = user,
  }) async {
    final result = await app.operations.handle({
      'action': 'operations',
      'page': page,
      'project': key,
      'op': op,
      'ref': ref,
      'fields': values,
    }, () async => who);
    final cards = (result['cards'] as List).cast<RowData>();
    if (['p94', 'p95', 'p96'].contains(page)) {
      final manual = cards.removeLast();
      expect(
        manual['title'],
        page == 'p96' ? 'Manual · Initial installation' : 'Manual · Restarting',
      );
      expect(manual['url'], endsWith(page == 'p96' ? '#L5-L7' : '#L29-L31'));
    }
    return cards;
  }

  Future<List<RowData>> act(
    String page,
    RowData action, {
    RowData values = const {},
    RowData who = user,
  }) => panel(
    page,
    op: action['op'],
    ref: action['ref'],
    values: {...action['fixed'], ...values},
    who: who,
  );
  Future<void> seed(String kind, String id, Object body) =>
      app.db.customStatement(
        'INSERT OR REPLACE INTO operations VALUES(?,?,?,?)',
        [key, kind, id, jsonEncode(body)],
      );
  const target = {'kind': 'Android', 'system': '15', 'screen': 'compact'};
  const machine = {
    'state': 'active',
    'verified': true,
    'os': 'Linux',
    'id': 'local',
  };
  const device = {
    ...target,
    'online': true,
    'authorized': true,
    'alias': 'local-only-name',
    'tests': ['integration'],
  };
  Future<RowData> register({
    RowData patch = const {},
    RowData who = user,
  }) async {
    await seed('machine', 'local', {...machine, 'seen': app.access.now()});
    final cards = await panel(
      'p76',
      op: 'import',
      who: who,
      values: {
        'Machine': 'local',
        'Profile JSON': jsonEncode({...device, ...patch}),
      },
    );
    expect(jsonEncode(cards), isNot(contains('local-only-name')));
    return cards.last;
  }

  test(
    'project proof exports and checks agree on every phase from 541 to 570',
    () async {
      final cards = (await panel('proof_projects')).skip(1).toList();
      expect(cards, hasLength(30));
      for (final (index, card) in cards.indexed) {
        final phase = 541 + index;
        expect(jsonDecode(card['export'])['case']['phase'], phase);
        final example = evaluateTrial(phase);
        expect(evaluateTrial(phase, jsonEncode(example))['failed'], isEmpty);
      }
      for (final (phase, change) in [
        (541, {'untracked': 1}),
        (551, {'restored': 'other'}),
        (561, {'changed': 1}),
      ]) {
        final raw = jsonEncode({...evaluateTrial(phase), ...change});
        expect(evaluateTrial(phase, raw)['failed'], isNotEmpty);
      }
    },
  );

  // These digests bind the complete case definitions from the reference
  // panels, including the issue number, title and ordered checks.
  final trials = jsonDecode(
    File('test/trial_panels.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  for (final entry in trials.entries) {
    final name = entry.key, contract = entry.value;
    test('$name exports every original case and checks its example', () async {
      final cards = (await panel(name)).skip(1).toList();
      final cases = [
        for (final card in cards) jsonDecode(card['export'])['case'] as Map,
      ];
      expect(cases, hasLength(contract['count']));
      expect(orderHash(cases), contract['sha256']);
      for (final item in cases) {
        final phase = item['phase'] as int;
        final check = evaluateTrial(phase, jsonEncode(evaluateTrial(phase)));
        expect(check['issue'], item['issue'], reason: 'phase $phase');
        expect(check['failed'], isEmpty, reason: 'phase $phase');
        expect(check, containsPair('release', null));
        expect(() => evaluateTrial(phase, '{}'), throwsFormatException);
      }
    });
    test('$name identifies the precise failed checks in every block', () {
      final broken = contract['broken'] as Map;
      final phases = (acceptancePacks[name]!['cases'] as List)
          .map((item) => item['phase'] as int)
          .where((phase) => phase % 10 == 1);
      expect(broken.keys, unorderedEquals(phases.map((phase) => '$phase')));
      for (final phase in phases) {
        final edge = broken['$phase'];
        final raw = jsonEncode({
          ...evaluateTrial(phase),
          ...edge['change'] as Map,
        });
        final result = evaluateTrial(phase, raw);
        expect(result['failed'], isNotEmpty);
        expect(result['failed'], edge['failed'], reason: 'phase $phase');
        expect(result, containsPair('release', null));
      }
    });
  }

  test('device profile redacts identifiers and enforces fresh verified hosts and supported screens', () {
    const row = {
      'id': 'private-id',
      'name': 'private-name',
      'targetPlatform': 'android-arm64',
      'sdk': 'Android 15 (API 35)',
      'isSupported': true,
    };
    final profile = localDeviceProfile(
      row,
      'kompakt',
      [1, 2],
      true,
      observed: 100,
    );
    expect(jsonEncode(profile), isNot(contains('private')));
    expect(profile['system'], '15');
    expect(profile['kind'], 'Android');
    expect(profile['screen'], 'compact');
    expect(profile['tests'], contains('performance'));
    expect(
      localDeviceProfile(
        {...row, 'emulator': true},
        'mittel',
        [1, 2],
        false,
      )['tests'],
      isNot(contains('performance')),
    );
    expect(
      localDeviceProfile(row, 'wide', [1, 3], true)['alias'],
      isNot(profile['alias']),
    );
    final host = {...machine, 'seen': 100};
    expect(deviceReady(profile, host, 110), isTrue);
    expect(deviceReady(profile, host, 99), isFalse);
    expect(deviceReady(profile, {...host, 'seen': 401}, 401), isFalse);
    expect(deviceReady({...profile, 'authorized': false}, host, 110), isFalse);
    final ios = {...profile, 'kind': 'iOS-Simulator'};
    expect(deviceReady(ios, host, 110), isFalse);
    expect(deviceReady(ios, {...host, 'os': 'Darwin'}, 110), isTrue);
    expect(
      () => validateMatrix([
        target,
        {...target, 'screen': 'kompakt'},
      ]),
      denied,
    );
    expect(
      () => validateMatrix([
        {...target, 'serial': 'raw'},
      ]),
      denied,
    );
  });
  test('device clean-up persists across status changes and requires an administrator', () async {
    await expectLater(register(who: operator), denied);
    await expectLater(
      register(patch: {'observed': app.access.now() - 300}),
      denied,
    );
    final offline = await register(patch: {'online': false});
    expect(offline['lines'].last, 'Check for clean-up');
    final clean = (await register())['actions'].single;
    await expectLater(
      act('p76', clean, values: {'Confirmation': 'CLEANED'}, who: operator),
      denied,
    );
    await expectLater(
      act('p76', clean, values: {'Confirmation': 'maybe'}),
      denied,
    );
    final ready = await act('p76', clean, values: {'Confirmation': 'CLEANED'});
    expect(ready.last['lines'].last, 'Available');
    final reserve = ready.last['actions'].single;
    final reserved = await act('p76', reserve);
    expect(reserved.last['lines'].last, 'Reserved');
    await expectLater(act('p76', reserve, who: operator), denied);
    await expectLater(
      act('p76', reserved.last['actions'].single, who: operator),
      denied,
    );
    await act('p76', reserved.last['actions'].single);
    expect((await register())['lines'].last, 'Available');
    final storage = await app.db.rows(
      "SELECT body FROM operations WHERE kind='device'",
    );
    expect(storage, hasLength(1));
    expect(storage.single['body'], isNot(contains('local-only-name')));
  });
  test(
    'device matrix retries only the disconnected screen after recheck',
    () async {
      final compact = (await register())['actions'].single;
      await act('p76', compact);
      const wide = {'alias': 'second', 'screen': 'breit'};
      await register(patch: wide);
      final second = (await panel('p76'))
          .singleWhere((card) => card['lines'].contains('wide'))['actions']
          .single;
      await act('p76', second, who: operator);
      Future<List<RowData>> preview() => panel(
        'p77',
        op: 'plan',
        values: {
          'Test': 'integration_test/example_test.dart',
          'Objectives JSON': jsonEncode([
            target,
            {...target, 'screen': 'wide'},
          ]),
        },
      );
      expect((await preview()).last['lines'].last, contains('0 Available'));
      await panel('p76', op: 'free', ref: second['ref'], who: operator);
      await act('p76', second);
      final confirm = (await preview()).last['actions'].single;
      final plan = await act('p77', confirm);
      Future<RowData> request(int index) async => (await act(
        'p77',
        plan[index]['actions'].single,
        values: {'Device': (index == 1 ? compact : second)['ref']},
      ))[index];
      Future<List<RowData>> submit(RowData pending) => act(
        'p77',
        pending['actions'].last,
        values: {
          'Result JSON': jsonEncode({
            ...jsonDecode(pending['export']),
            'state': 'passed',
          }),
        },
      );
      final first = await request(1);
      final old = await request(2);
      expect((await preview()).last['lines'].last, contains('0 Available'));
      await expectLater(panel('p77', op: 'cancel', ref: 'unknown'), denied);
      expect(
        jsonDecode(first['export'])['id'],
        isNot(jsonDecode(old['export'])['id']),
      );
      expect((await submit(first)).last['title'], '1 of 2 passed');
      await register(patch: {...wide, 'online': false});
      await expectLater(submit(old), denied);
      await act('p77', old['actions'].first);
      await expectLater(request(1), denied);
      await expectLater(request(2), denied);
      await register(patch: wide);
      await expectLater(request(2), denied);
      await panel('p76', op: 'free', ref: second['ref']);
      await panel(
        'p76',
        op: 'clean',
        ref: second['ref'],
        values: {'Confirmation': 'CLEANED'},
      );
      await act('p76', second);
      final fresh = await request(2);
      expect(
        jsonDecode(old['export'])['id'],
        isNot(jsonDecode(fresh['export'])['id']),
      );
      await expectLater(submit(old), denied);
      expect((await submit(fresh)).last['title'], '2 of 2 passed');
      expect(
        await app.db.rows(
          "SELECT id FROM operations WHERE kind='deviceHistory'",
        ),
        hasLength(3),
      );
      await commit();
      await expectLater(submit(fresh), denied);
      await expectLater(request(2), denied);
      await expectLater(act('p77', fresh['actions'].first), denied);
    },
  );

  test('releasing a device invalidates pending work across checkout changes', () async {
    final reserve = (await register())['actions'].single;
    final id = reserve['ref'];
    await act('p76', reserve);
    final original = head;
    final preview = await panel(
      'p77',
      op: 'plan',
      values: {
        'Test': 'integration_test/example_test.dart',
        'Objectives JSON': jsonEncode([target]),
      },
    );
    final plan = await act('p77', preview.last['actions'].single);
    final request = plan[1]['actions'].single;
    Future<RowData> start() async =>
        (await act('p77', request, values: {'Device': id}))[1];
    final pending = await start();
    final job = jsonDecode(pending['export']);
    // Releasing is still possible after leaving the checkout with pending work.
    await commit();
    await expectLater(panel('p76', op: 'free', ref: id, who: operator), denied);
    await panel('p76', op: 'free', ref: id);
    await act('p76', reserve);
    await git(['checkout', '--detach', original]);
    await expectLater(
      act(
        'p77',
        pending['actions'].last,
        values: {
          'Result JSON': jsonEncode({...job, 'state': 'passed'}),
        },
      ),
      denied,
    );
    final history = await app.db.rows(
      "SELECT body FROM operations WHERE project=? AND kind='deviceHistory' AND id=?",
      [key, job['id']],
    );
    expect(jsonDecode(history.single['body'])['state'], 'cancelled');
    expect(jsonDecode((await start())['export'])['id'], isNot(job['id']));
  });

  test('device matrix binds plan, job, owner and results and retains cancellation history', () async {
    final reserve = (await register())['actions'].single;
    await act('p76', reserve);
    final preview = await panel(
      'p77',
      op: 'plan',
      values: {
        'Test': 'integration_test/example_test.dart',
        'Objectives JSON': jsonEncode([target]),
      },
    );
    final confirm = preview.last['actions'].single;
    final plan = await act('p77', confirm);
    final request = plan[1]['actions'].single;
    final values = {'Device': reserve['ref']};
    await expectLater(
      act('p77', request, values: values, who: operator),
      denied,
    );
    final pending = (await act('p77', request, values: values))[1];
    await expectLater(act('p77', request, values: values), denied);
    await expectLater(act('p77', confirm), denied);
    await act('p77', pending['actions'].first);
    final retried = (await act('p77', request, values: values))[1];
    final job = jsonDecode(retried['export']);
    final result = retried['actions'].last;
    Future<List<RowData>> submit(RowData data) => act(
      'p77',
      result,
      values: {
        'Result JSON': jsonEncode({...data, 'state': 'passed'}),
      },
    );
    await expectLater(submit(jsonDecode(pending['export'])), denied);
    await expectLater(submit({...job, 'commit': 'other'}), denied);
    expect((await submit(job)).last['title'], '1 of 1 passed');
    await expectLater(submit(job), denied);
    expect(
      await app.db.rows("SELECT id FROM operations WHERE kind='deviceHistory'"),
      hasLength(2),
    );
    await commit();
    await expectLater(act('p77', confirm), denied);
    expect((await panel('p77')).last['title'], 'No current matrix');
  });
  test('device runner limits argv to a clean tracked integration test in the approved checkout', () async {
    final job = {
      'test': 'integration_test/example_test.dart',
      'commit': head,
      'device': 'alias',
      'id': 'job',
    };
    var starts = 0;
    Future<RowData> run(RowData value, String id) => approvedIntegration(
      checkout,
      value,
      id,
      execute: (dir, args, stop, log) async {
        expect(
          dir.resolveSymbolicLinksSync(),
          checkout.resolveSymbolicLinksSync(),
        );
        expect(args, ['test', job['test'], '-d', 'physical:123']);
        starts++;
        return 0;
      },
    );
    final result = await run(job, 'physical:123');
    expect(result, {...job, 'state': 'passed'});
    await expectLater(run(job, '--reporter'), denied);
    await expectLater(
      run({...job, 'test': '../integration_test/example_test.dart'}, 'ok'),
      denied,
    );
    await expectLater(run({...job, 'commit': 'old'}, 'ok'), denied);
    File('${checkout.path}/new').writeAsStringSync('dirty');
    await expectLater(run(job, 'physical:123'), denied);
    expect(starts, 1);
  });
  test('golden converts legacy RGBA frames and matches Python bounds, counts and diff pixels', () {
    final fixtures = jsonDecode(
      File('test/fixtures/golden.json').readAsStringSync(),
    );
    for (final row in fixtures) {
      final int size = row['w'] * row['h'] * 4;
      Uint8List decode(String key) {
        final parts = goldenParts(
          base64Decode(row[key]),
          head,
          'Widget',
          'skia',
          'Geist',
        );
        return unpackGolden(parts.map((part) => part['data']).join(), size);
      }

      final before = decode('before'), after = decode('after');
      final delta = goldenDiff(before, after, row['w']);
      expect(delta.count, row['count']);
      expect(delta.bounds, row['bounds']);
      expect(delta.pixels, unpackGolden(row['diff'], size));
      expect(goldenDiff(before, before, row['w']).bounds, isNull);
    }
    final valid = zlib.encode(Uint8List(16));
    expect(() => unpackGolden(base64Encode(valid), 2), throwsA(anything));
    expect(
      () => unpackGolden(base64Encode([...valid, 1]), 16),
      throwsA(anything),
    );
    expect(
      () => unpackGolden(base64Encode([...valid, ...valid]), 16),
      throwsA(anything),
    );
    expect(
      () => unpackGolden(base64Encode(valid.sublist(0, valid.length - 1)), 16),
      throwsA(anything),
    );
    expect(() => unpackGolden(base64Encode(valid), 17), denied);
  });
  test('golden uploads are ordered, isolated by account and pinned to the current commit', () async {
    final random = Random(81);
    final bytes = Uint8List.fromList(
      List.generate(4 * 100 * 100, (_) => random.nextInt(256)),
    );
    final png = img.encodePng(
      img.Image.fromBytes(
        width: 100,
        height: 100,
        bytes: bytes.buffer,
        numChannels: 4,
      ),
    );
    final parts = goldenParts(png, head, 'Login', 'skia', 'Geist').toList();
    expect(parts, hasLength(2));
    Future<List<RowData>> upload(RowData row, [RowData who = user]) => panel(
      'p78',
      op: 'upload',
      values: {'Enter JSON': jsonEncode(row)},
      who: who,
    );
    await expectLater(upload(parts.last), denied);
    await expectLater(upload({...parts.first, 'width': 99999999}), denied);
    await upload(parts.first);
    await expectLater(upload(parts.last, operator), denied);
    await expectLater(upload({...parts.last, 'sha': 'changed'}), denied);
    final image = (await upload(parts.last)).last;
    expect(image['images'], hasLength(1));
    expect(
      img
          .decodePng(base64Decode(image['images'].first))!
          .getBytes(order: img.ChannelOrder.rgba),
      bytes,
    );
    final accept = image['actions'].single;
    await expectLater(act('p78', accept, values: {'Reason': ''}), denied);
    final accepted = (await act(
      'p78',
      accept,
      values: {'Reason': 'Verified'},
    )).last;
    expect(accepted['images'], hasLength(3));
    expect(accepted['lines'].last, contains('0 different pixels'));
    final rgba = 'ff0000ff' * 10000;
    final changed = (await upload({
      'rgba': rgba,
      'width': 100,
      'height': 100,
      'widget': 'Login',
      'renderer': 'skia',
      'font': 'Geist',
    })).last;
    expect(changed['lines'].last, contains('[0, 0, 99, 99]'));
    final stale = await act('p78', accept, values: {'Reason': 'old'});
    expect(stale.last['lines'], changed['lines']);
    await commit();
    expect((await panel('p78')).last['lines'].last, 'Updating required');
    await expectLater(upload(parts.first), denied);
  });
  test('layout exposes 16 profiles, links one task per issue and separates manual evidence', () async {
    final cards = await panel('p79');
    expect(cards, hasLength(17));
    final label = cards[1]['title'];
    const node = {
      'location': 'OK',
      'interactive': true,
      'width': 30,
      'height': 50,
      'overflow': true,
      'label': '',
      'focus': 1,
    };
    expect(scanLayout([node, node]).last, contains('focus order'));
    expect(
      scanLayout([
        {...node, 'width': 50, 'label': 'OK', 'overflow': false},
      ]),
      isEmpty,
    );
    final result = await panel(
      'p79',
      op: 'scan',
      values: {
        'Profile': label,
        'Enter JSON': jsonEncode({
          'nodes': [node],
        }),
      },
    );
    expect(result[1]['actions'], hasLength(3));
    final action = result[1]['actions'].first;
    await act('p79', action);
    await act('p79', action);
    expect(await app.db.rows('SELECT id FROM tasks'), hasLength(1));
    await panel(
      'p79',
      op: 'keyboard',
      values: {'Profile': label, 'Result': 'tab order'},
    );
    final manual = await panel(
      'p79',
      op: 'manual',
      values: {'Profile': label, 'Result': 'reader notes'},
    );
    final record = jsonDecode(manual[1]['export']);
    expect(record['screenreader'], 'reader notes');
    expect(record['keyboard'], 'tab order');
    expect(jsonDecode(manual[2]['export'])['keyboard'], 'Open');
    await commit();
    expect(jsonDecode((await panel('p79'))[1]['export'])['findings'], isNull);
  });
  test('measurement sample excludes warmup, shows p95, rejects unapproved adb input', () async {
    expect(
      androidSample(
        'TotalTime: 321',
        'TOTAL PSS: 2048',
        '95th percentile: 24ms',
      ),
      (321, 2, 24),
    );
    expect(measurementStats([900, 1, 2, 100], 1)?['p95'], 100);
    expect(measurementStats([1], 0), isNull);
    expect(() => measurementStats([1, -1, 2], 0), denied);
    final calls = <List<String>>[];
    Future<String> probe(List<String> args) async {
      calls.add(args);
      expect(args.take(3), ['-s', 'test:1', 'shell']);
      return switch (args[3]) {
        'getprop' => '1',
        'am' => 'Status: ok\nTotalTime: 321',
        _ => args[4] == 'meminfo' ? 'TOTAL PSS: 2048' : '95th percentile: 24ms',
      };
    }

    final args = [
      'org.example/.MainActivity',
      head,
      'profile',
      'sample',
      'Login',
      '--approved-test-device',
      'test:1',
      '--samples',
      '4',
    ];
    await expectLater(
      collectAndroid(['injected; command', ...args.skip(1)], probe: probe),
      denied,
    );
    expect(calls, isEmpty);
    final row = await collectAndroid(args, probe: probe, settle: () async {});
    expect(calls, hasLength(13));
    expect(row['deviceKind'], 'emulator');
    expect(row['frameMs'], [24, 24, 24, 24]);
    expect(jsonEncode(row), isNot(contains('test:1')));
    Future<RowData> compare(RowData change) async => (await panel(
      'p80',
      op: 'compare',
      values: {
        'Enter JSON': jsonEncode({
          'base': row,
          'current': {...row, ...change},
          'limits': {'coldMs': 400, 'memoryMiB': 3, 'frameMs': 25},
        }),
      },
    ))[1];
    final current = await compare({
      'frameMs': [900, 24, 25, 26],
    });
    expect(current['lines'][3], contains('Δ +2.00 · Limit 25 · Exceeding'));
    expect(
      jsonDecode(
        current['export'],
      )['current']['metrics']['frameMs']['deviation'],
      0.816,
    );
    expect(
      (await compare({'warmup': 0}))['lines'].last,
      'Non-comparable environment',
    );
    await expectLater(compare({'commit': 'invalid'}), denied);
  });
  test(
    'package links use committed dependencies without exposing checkout paths',
    () async {
      File('${checkout.path}/pubspec.yaml').writeAsStringSync(
        'name: softwarefactory\ndependencies:\n  lib:\n    path: ../private\n',
      );
      File('${checkout.path}/pubspec.lock')
          .writeAsStringSync('packages:\n  extra:\n    source: git\n');
      await commit();
      File('${checkout.path}/pubspec.yaml').writeAsStringSync('name: wrong\n');
      final result = await panel('p81');
      expect(result, hasLength(2));
      final data = jsonDecode(result.first['export']);
      expect(jsonEncode(result), isNot(contains('private')));
      expect(data['projects'][key]['name'], key);
      expect(data['edges'], hasLength(2));
      expect(data['edges'][0]['source'], 'git');
      expect(data['edges'][1]['source'], 'path');
      expect(packageSubset(data, ['--project', 'unrelated'])['edges'], isEmpty);
      expect(packageSubset(data, ['--project', key]), data);
      await expectLater(panel('p81', op: 'save'), denied);
      await git([
        'remote',
        'set-url',
        'origin',
        'https://github.com/sample_apps/another.git',
      ]);
      expect((await panel('p81')), hasLength(1));
    },
  );
  test('public API compares two pinned revisions, requires a public entry and preserves GitHub lines', () async {
    File('${checkout.path}/lib/a.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync("export 'src/b.dart';");
    final file = File('${checkout.path}/lib/src/b.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('int x(int n) => n;\nint _secret() => 3;');
    await commit();
    final before = head;
    file.writeAsStringSync('int x(String n) => 0;\nint y() => 2;');
    await commit();
    final data = await inspectDartApi(
      checkout,
      'lib/a.dart',
      before,
      head,
      offline: true,
    );
    expect(data['version'], 'Checking Major');
    final fields = {'Baseline': before, 'Library': 'lib/a.dart'};
    final result = await panel('p82', op: 'compare', values: fields);
    expect(result, hasLength(5));
    expect(jsonDecode(result[1]['export'])['changes'], data['changes']);
    expect(result[2]['url'], endsWith('$before/lib/src/b.dart#L1-L1'));
    expect(result[4]['url'], endsWith('$head/lib/src/b.dart#L2-L2'));
    await expectLater(
      panel(
        'p82',
        op: 'compare',
        values: {...fields, 'Library': 'lib/src/b.dart'},
      ),
      denied,
    );
    await expectLater(
      panel('p82', op: 'compare', values: {...fields, 'Baseline': 'HEAD^'}),
      denied,
    );
    await commit();
    expect(await panel('p82'), hasLength(1));
  });
  test('SDK matrix identifies version steps, lock drift, invalid reports and reduced availability', () async {
    expect(await installedSdkVersion(File('missing-sdk')), isNull);
    expect(sdkDifference(null, {}), 'SDK missing');
    expect(sdkDifference({'tests': 'failed'}, {'tests': 'passed'}), 'tests');
    expect(sdkDelta({'a': '1'}, {'a': '2', 'b': '3'}), {
      'a': ['1', '2'],
      'b': [null, '3'],
    });
    final report = {
      'commit': head,
      'minimum': '3.9.0',
      'reference': '3.10.0',
      'candidate': '3.11.0',
      'base': {
        'resolution': 'passed',
        'tests': 'passed',
        'lock': 'a' * 64,
        'packages': {'alpha': '1.0.0'},
      },
      'target': {
        'resolution': 'passed',
        'tests': 'passed',
        'lock': 'b' * 64,
        'packages': {'alpha': '2.0.0'},
      },
    };
    Future<List<RowData>> submit(RowData patch) => panel(
      'p84',
      op: 'save',
      values: {
        'Enter JSON': jsonEncode({...report, ...patch}),
      },
    );
    final result = await submit({});
    expect(result.last['title'], 'Lock file modified');
    expect(result.last['lines'].first, contains('2.0.0'));
    final byMember = await submit({
      'directory': 'packages/core',
      'target': {'resolution': 'failed'},
    });
    expect(
      byMember.map((card) => card['title']),
      containsAll(['resolution', 'Lock file modified']),
    );
    expect(jsonEncode(byMember), contains('Directory · packages/core'));
    expect(jsonEncode(byMember), contains('Directory · .'));
    final failed = await submit({
      'directory': r'packages\core',
      'base': {'resolution': 'failed'},
      'target': {'resolution': 'failed'},
    });
    expect(failed, hasLength(byMember.length));
    expect(
      failed.map((card) => card['title']),
      contains('Both failed · resolution'),
    );
    for (final invalid in [
      '/other',
      '../escape',
      r'C:\User',
      'app/./test',
      'bad\nname',
    ]) {
      await expectLater(submit({'directory': invalid}), denied);
    }
    for (final invalid in [
      {'resolution': 'failed', 'tests': 'passed'},
      {'resolution': 'failed', 'lock': 'a' * 64},
      {'resolution': 'passed', 'tests': 'failed', 'build': 'passed'},
      {
        'resolution': 'failed',
        'packages': {'old': '1.0.0'},
      },
      {'lock': 'a' * 64},
    ]) {
      await expectLater(submit({'target': invalid}), denied);
    }
    await expectLater(submit({'minimum': '3.10.1'}), denied);
    await expectLater(submit({'commit': 'old'}), denied);
    await expectLater(
      submit({
        'target': {
          'packages': {'a': '../path'},
        },
      }),
      denied,
    );
    await expectLater(
      submit({
        'base': {'token': 'secret'},
      }),
      denied,
    );
    await expectLater(
      sdkMatrix([checkout.path, 'dart', 'dart', '--versions', '1', '2', '3']),
      denied,
    );
    expect(
      (await sdkMatrix([
        checkout.path,
        'absent',
        'absent',
        '--versions',
        '1',
        '2',
        '3',
        '--trusted',
        '--preflight',
      ]))['ready'],
      isFalse,
    );
  });
  test('migration ordering handles cycles, missing consumer tests and invalid keys', () {
    const after = {
      'a': [],
      'b': ['a'],
    };
    expect(migrationBlockers(['a', 'b'], after, {'a', 'b'}), isEmpty);
    expect(migrationBlockers(['b', 'a'], after, {'a'}), hasLength(2));
    expect(
      migrationBlockers(
        ['a', 'b'],
        {
          ...after,
          'a': ['b'],
        },
        {},
      ),
      ['Cycle'],
    );
    expect(
      () => migrationBlockers(['a', 'a'], after, {}),
      throwsA(isA<Denied>()),
    );
  });
  test('consumer trials use isolated worktrees, pin both sides and bind migration tasks to successful evidence', () async {
    final provider = checkout;
    File('${provider.path}/pubspec.yaml')
        .writeAsStringSync('name: softwarefactory\n');
    await commit();
    final providerHead = head;
    final consumer = Directory('${state.path}/consumer')..createSync();
    checkout = consumer;
    await git(['init', '-b', 'main']);
    await git([
      'remote',
      'add',
      'origin',
      'https://github.com/sample_apps/demobutton.git',
    ]);
    final spec = File('${consumer.path}/pubspec.yaml')
      ..writeAsStringSync(
        'name: demo_button\ndependencies:\n  flutter:\n    sdk: flutter\n  softwarefactory: any\n',
      );
    File('${consumer.path}/test/a_test.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('void main(){}');
    await commit();
    File('${state.path}/checkouts.json').writeAsStringSync(
      jsonEncode({key: provider.path, 'demobutton': consumer.path}),
    );
    final visible = await panel('p83');
    expect(visible, hasLength(1));
    expect(await panel('p83', who: operator), isEmpty);
    final plan = jsonDecode(visible.single['export']) as RowData;
    expect(plan['providerHead'], providerHead);
    expect(plan['consumerHead'], head);
    final original = spec.readAsStringSync();
    final sources = <String>{};
    Future<int> execute(Directory dir, List<String> args) async {
      sources.add(dir.path);
      expect(dir.path, isNot(consumer.path));
      if (args.first == 'pub') {
        expect(args, ['pub', 'get', '--offline']);
        return 0;
      }
      final override = File('${dir.path}/pubspec_overrides.yaml');
      if (!override.existsSync()) return 0;
      final data = jsonDecode(override.readAsStringSync());
      final path = data['dependency_overrides'][key]['path'];
      expect(path, isNot(provider.path));
      expect(File('$path/pubspec.yaml').readAsStringSync(), contains(key));
      return 1;
    }

    Future<RowData> run(RowData request) => consumerTrial(
      request,
      consumer,
      provider,
      app.board.projects,
      execute: execute,
    );
    final report = await run(plan);
    expect(sources, hasLength(2));
    expect(sources.every((s) => !Directory(s).existsSync()), isTrue);
    expect(spec.readAsStringSync(), original);
    expect(
      File('${consumer.path}/pubspec_overrides.yaml').existsSync(),
      isFalse,
    );
    expect(report['steps']['candidate'], {'pub': 'passed', 'test': 'failed'});
    final submit = visible.single['actions'].single;
    Future<List<RowData>> deliver(RowData row) =>
        act('p83', submit, values: {'Enter JSON': jsonEncode(row)});
    expect((await deliver(report)).single['lines'].last, 'Regression');
    await expectLater(deliver({...report, 'plan': 'wrong'}), denied);
    await expectLater(
      run({
        ...plan,
        'widgetTests': ['test/../a_test.dart'],
      }),
      denied,
    );
    expect(consumerVerdict('failed', 'failed'), 'Baseline already failed');
    expect(consumerVerdict('missing', 'failed'), 'Open');
    final preview = {
      'Enter JSON': jsonEncode({
        'sequence': ['demobutton'],
        'after': {'demobutton': []},
        'transition': {'demobutton': '2.0.0'},
        'rollback': {'demobutton': '1.0.0'},
      }),
    };
    Future<RowData> draft() async =>
        (await panel('p85', op: 'preview', values: preview)).last;
    expect((await draft())['actions'], isEmpty);
    await seed('api', providerHead, {
      'changes': [
        {'symbol': 'Widget'},
      ],
    });
    expect((await draft())['actions'], isEmpty);
    await deliver({...report, 'candidate': 'passed'});
    final action = (await draft())['actions'].single;
    await act('p85', action);
    await act('p85', action);
    expect(await app.db.rows('SELECT id FROM tasks'), hasLength(1));
    await commit();
    await expectLater(act('p85', action), denied);
    await expectLater(run(plan), denied);
    // A report prepared on the previous checkout must not be acknowledged
    // as a successful import after a commit, even if its own digest matches.
    await expectLater(deliver({...report, 'candidate': 'passed'}), denied);
    final current = (await panel('p83')).single;
    expect(current['lines'].last, 'Open');
    final latest = current['actions'].single;
    expect(latest['ref'], isNot(submit['ref']));
    checkout = provider;
    await commit();
    await expectLater(
      act(
        'p83',
        latest,
        values: {
          'Enter JSON': jsonEncode({...report, 'plan': latest['ref']}),
        },
      ),
      denied,
    );
    expect((await draft())['actions'], isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('storage revalidates age, references, links, actor and file identity before cleanup', () async {
    final folder = Directory('${state.path}/evidence/$key')
      ..createSync(recursive: true);
    final old = DateTime.now().subtract(const Duration(days: 40));
    File write(String name) => File('${folder.path}/$name')
      ..writeAsStringSync(name)
      ..setLastModifiedSync(old);
    final a = write('a.log'),
        b = write('b.tmp'),
        c = write('c.log'),
        zip = write('backup.zip'),
        d = write('d.log');
    File('${folder.path}/new.log').writeAsStringSync('new');
    if (!Platform.isWindows) {
      Link('${folder.path}/link.tmp').createSync(b.path);
      final result = await Process.run('ln', [
        d.path,
        '${folder.path}/other.log',
      ]);
      expect(result.exitCode, 0);
    }
    await seed('proof', 'protected', {'source': 'c.log'});
    await expectLater(panel('p93', op: 'preview', who: operator), denied);
    final cards = await panel('p93', op: 'preview');
    final before = jsonDecode(cards.first['export']) as List;
    String reason(String name) =>
        before.singleWhere((r) => r['name'] == name)['reason'];
    expect(reason('a.log'), '');
    expect(reason('b.tmp'), '');
    expect(reason('c.log'), 'Referenced');
    expect(reason('backup.zip'), 'Reserved');
    expect(reason('new.log'), 'Younger than 30 Days');
    if (!Platform.isWindows) {
      expect(reason('link.tmp'), 'Link or special file');
      expect(reason('d.log'), 'Link or special file');
    }
    final remove = cards.first['actions'].single;
    await expectLater(
      act('p93', remove, who: {...user, 'name': 'different'}),
      denied,
    );
    a.writeAsStringSync('edited');
    final outcome = await act('p93', remove);
    expect(jsonDecode(outcome.last['export'])['removed'], contains('b.tmp'));
    expect(a.readAsStringSync(), 'edited');
    expect(b.existsSync(), isFalse);
    expect(c.existsSync(), isTrue);
    expect(zip.existsSync(), isTrue);
    await expectLater(act('p93', remove), denied);
    write('eligible.tmp');
    final next = (await panel('p93', op: 'preview')).first['actions'].single;
    await seed('run', 'active', {'state': 'running'});
    await act('p93', next);
    expect(File('${folder.path}/eligible.tmp').existsSync(), isTrue);
  });
  test(
    'portable profile restore failure leaves no package or manifest behind',
    () async {
      final broken = File('${state.path}/broken.sqlite3');
      final db = sql.sqlite3.open(broken.path);
      try {
        // Duplicate IDs pass export but violate the restored primary key.
        db.execute("ATTACH DATABASE ? AS source", [app.db.file.path]);
        db.execute('CREATE TABLE tasks AS SELECT * FROM source.tasks');
        db.execute(
          "INSERT INTO main.tasks (id,project,title,revision,details,state) VALUES (1,'softwarefactory','example',1,'{}','todo')",
        );
        db.execute("INSERT INTO main.tasks SELECT * FROM main.tasks");
      } finally {
        db.close();
      }
      final source = broken.readAsBytesSync();
      final target = Directory('${state.path}/transfer');
      await expectLater(
        profileTransfer(broken, target),
        throwsA(isA<sql.SqliteException>()),
      );
      expect(target.existsSync(), isFalse);
      expect(
        state.listSync().where((e) => e.path.contains('.factory-transfer-')),
        isEmpty,
      );
      expect(broken.readAsBytesSync(), source);
    },
  );

  test('portable profile restores only permitted tables into a fresh verified target', () async {
    await app.db.customStatement(
      "INSERT INTO accounts VALUES('secret-name','secret-name','admin','[]',1,X'00',X'00')",
    );
    await app.db.customStatement(
      "INSERT INTO board_views(owner,name,filters,revision,startup) VALUES('secret-name','private-view','{}',1,0)",
    );
    await app.db.customStatement(
      "INSERT INTO tasks(project,title) VALUES('softwarefactory','Übertragung')",
    );
    await seed('layout', 'sample', ['OK']);
    await seed('run', 'private-run', {'id': 'private-run', 'state': 'waiting'});
    await seed('pair', 'private-pair', {'token': 'private-value'});
    await serviceStatus(app, 0);
    final status = File('${state.path}/desktop-status.db');
    final folder = Directory('${state.path}/offline');
    final plan = await profileTransfer(app.db.file, folder, status: status);
    expect(plan['imported']['operations'], 1);
    expect(plan['imported']['tasks'], 1);
    expect(plan['restoreMs'], greaterThanOrEqualTo(0));
    expect(plan['imported']['days'], greaterThan(0));
    expect(plan['countDifferences'].values.every((v) => v == 0), isTrue);
    expect(
      File('${folder.path}/profile/desktop-status.db').existsSync(),
      isTrue,
    );
    expect(File('${folder.path}/board_views.json').existsSync(), isFalse);
    final expected = <String, List<RowData>>{};
    for (final item in plan['entries']) {
      final String name = item['name'];
      final raw = File('${folder.path}/$name').readAsStringSync();
      expect(raw, isNot(contains('private-')));
      expect(raw, isNot(contains('secret-name')));
      expected[name.substring(0, name.length - 5)] = (jsonDecode(raw) as List)
          .cast<RowData>();
    }
    expect(plan['paused'], isTrue);
    verifyPortableData(folder, plan, expected);
    final altered = jsonDecode(jsonEncode(plan));
    altered['entries'].first['count']++;
    expect(
      () => verifyPortableData(folder, altered, expected),
      throwsA(isA<Denied>()),
    );
    for (final key in ['accounts', 'board_views', 'operations']) {
      final rows = <RowData>[
        {'kind': 'pair', 'token': 'synthetic'},
      ];
      final raw = utf8.encode(jsonEncode(rows));
      final file = File('${folder.path}/$key.json');
      final original = file.existsSync() ? file.readAsBytesSync() : null;
      try {
        file.writeAsBytesSync(raw);
        final forged = {
          'schema': 1,
          'paused': true,
          'entries': [
            {
              'name': '$key.json',
              'size': raw.length,
              'count': 1,
              'sha256': sha256.convert(raw).toString(),
            },
          ],
        };
        expect(
          () => verifyPortableData(folder, forged, {key: rows}),
          throwsA(isA<Denied>()),
        );
      } finally {
        if (original == null) {
          file.deleteSync();
        } else {
          file.writeAsBytesSync(original);
        }
      }
    }
    final raw = File('${folder.path}/tasks.json');
    final bytes = raw.lengthSync();
    raw.writeAsStringSync(
      raw.readAsStringSync().replaceFirst('Übertragung', 'ÜbertragunX'),
    );
    expect(raw.lengthSync(), bytes);
    expect(jsonDecode(raw.readAsStringSync()).single['title'], 'ÜbertragunX');
    expect(
      () => verifyPortableData(folder, plan, expected),
      throwsA(isA<Denied>()),
    );
    raw.writeAsStringSync('[]');
    expect(
      () => verifyPortableData(folder, plan, expected),
      throwsA(isA<Denied>()),
    );
    raw.deleteSync();
    expect(
      () => verifyPortableData(folder, plan, expected),
      throwsA(isA<Denied>()),
    );
    await expectLater(profileTransfer(app.db.file, folder), denied);
    final copy = sql.sqlite3.open(
      '${folder.path}/profile/board.sqlite3',
      mode: sql.OpenMode.readOnly,
    );
    try {
      expect(
        copy.select('SELECT title FROM tasks').single['title'],
        'Übertragung',
      );
      for (final name in [
        'sessions',
        'accounts',
        'board_views',
        'order_decisions',
      ]) {
        expect(copy.select('SELECT * FROM $name'), isEmpty);
      }
    } finally {
      copy.close();
    }
    final sample = await panel('p94', op: 'probe');
    expect(sample.last['title'], 'Verified copy');
    expect(
      jsonEncode(await panel('p94', who: operator)),
      isNot(contains('Verified copy')),
    );
    expect(await app.db.rows('SELECT name FROM accounts'), hasLength(1));
  });
  test('isolated recovery drills exercise storage full, pending delivery and interrupted workers', () async {
    final rows = await panel('p95', op: 'test', who: operator);
    final report = jsonDecode(rows.last['export']);
    expect(report['results'], hasLength(4));
    for (final r in report['results']) {
      expect(r['ok'], isTrue, reason: r.toString());
      expect(r['receipts'], 1);
      expect(r['cards'], 1);
      expect(r['decisions'], 0);
    }
    expect(report['results'].last['actual'], ['interrupted']);
    expect(await app.db.rows('SELECT id FROM tasks'), isEmpty);
    expect(
      await app.db.rows("SELECT id FROM operations WHERE kind='run'"),
      isEmpty,
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  Future<void> manifests() async {
    File('${checkout.path}/pubspec.yaml')
        .writeAsStringSync('name: demo\nenvironment: {sdk: ^3.0.0}\n');
    File('${checkout.path}/ui/pubspec.yaml')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        'name: portal\nenvironment: {sdk: ^3.0.0}\ndependencies: {flutter: {sdk: flutter}}\n',
      );
    File('${checkout.path}/ui/lib/main.dart').createSync(recursive: true);
    await commit();
  }

  test(
    'onboarding scans committed packages and rejects an obsolete assignment',
    () async {
      await manifests();
      File('${checkout.path}/pubspec.yaml').writeAsStringSync('unsupported!');
      await app.db.customStatement(
        "INSERT INTO accounts VALUES('writer','writer','admin','[]',1,X'00',X'00')",
      );
      await expectLater(panel('p96', op: 'scan', who: operator), denied);
      final list = await panel('p96', op: 'scan');
      expect(
        jsonDecode(list.first['export']),
        containsPair('kind', 'Dart package'),
      );
      expect(jsonDecode(list.first['export'])['tests'], [
        'integration_test/example_test.dart',
      ]);
      expect(jsonDecode(list.last['export'])['kind'], 'Flutter app');
      final button = list.first['actions'].single;
      await expectLater(
        act(
          'p96',
          button,
          values: {'Person': 'nobody', 'Environment': 'Linux'},
        ),
        denied,
      );
      final preview = (await act(
        'p96',
        button,
        values: {'Person': 'writer', 'Environment': 'Linux'},
      )).last;
      final confirm = preview['actions'].single;
      expect((await act('p96', confirm)).last['title'], 'Test profile stored');
      await expectLater(act('p96', confirm), denied);
      final previous = (await act(
        'p96',
        button,
        values: {'Person': 'writer', 'Environment': 'Windows'},
      )).last['actions'].single;
      await manifests();
      await expectLater(act('p96', previous), denied);
    },
  );
  test(
    'legacy screen aliases normalize without overwriting existing device input',
    () {
      for (final (old, current) in [
        ('kompakt', 'compact'),
        ('mittel', 'medium'),
        ('breit', 'wide'),
      ]) {
        final original = {'kind': 'Android', 'system': '15', 'screen': old};
        final row = {...original, 'screen': current};
        expect(validateMatrix([original]).single, row);
        expect(() => validateMatrix([row, original]), denied);
        expect(original['screen'], old);
      }
    },
  );

  test('onboarding exports registry keys for every Dart and Flutter package and app', () async {
    final config = File('${state.path}/projects.yaml')
      ..writeAsStringSync('{}\n');
    for (final framework in ['dart', 'flutter']) {
      for (final kind in ['app', 'package']) {
        final name = '${framework}_$kind';
        File('${checkout.path}/$name/pubspec.yaml')
          ..createSync(recursive: true)
          ..writeAsStringSync(
            'name: $name\nenvironment: {sdk: ^3.0.0}\n'
            '${framework == "flutter" ? "dependencies: {flutter: {sdk: flutter}}" : ""}\n',
          );
        if (kind == 'app')
          File('${checkout.path}/$name/lib/main.dart')
              .createSync(recursive: true);
      }
    }
    await commit();
    for (final kind in [
      'dart-app',
      'dart-package',
      'flutter-app',
      'flutter-package',
    ]) {
      final name = kind.replaceAll('-', '_');
      final result = await onboardProject(config, [
        checkout.path,
        'jonasermert/softwarefactory',
        '--key',
        'demo',
        '--scope',
        'Test',
        '--manifest',
        '$name/pubspec.yaml',
      ]);
      expect(result['plan']['add']['demo']['type'], kind);
      expect(result['check']['type'], kind);
      expect(config.readAsStringSync(), '{}\n');
    }
  });

  test('onboarding registry preview binds manifests, catalog bytes, origin and commit', () async {
    await manifests();
    final config = File('${state.path}/projects.yaml')
      ..writeAsStringSync('{}\n');
    final base = [checkout.path, 'jonasermert/softwarefactory'];
    expect((await onboardProject(config, base)).length, 2);
    final args = [...base, '--key', 'demo', '--scope', 'Quoted:\nother: ü'];
    await expectLater(onboardProject(config, args), denied);
    args.addAll(['--manifest', 'ui/pubspec.yaml']);
    Future<String> preview() async =>
        (await onboardProject(config, args))['plan']['confirmation'];
    Future<RowData> confirm(String token) =>
        onboardProject(config, [...args, '--confirm', token]);
    final token = await preview();
    expect(config.readAsStringSync(), '{}\n');
    await commit();
    await expectLater(confirm(token), denied);
    final current = await preview();
    config.writeAsStringSync('{}');
    await expectLater(confirm(current), denied);
    final applied = await confirm(await preview());
    expect(applied['check']['type'], 'flutter-app');
    expect(applied['plan']['applied'], true);
    expect(jsonEncode(applied['plan']['add']), contains('Quoted:'));
    await expectLater(preview(), denied);
    await git([
      'remote',
      'set-url',
      '--push',
      'origin',
      'https://github.com/sample_apps/another.git',
    ]);
    await expectLater(onboardProject(config, base), throwsFormatException);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('package pilot requires two current consumers, independent evidence, SDK stages and rollback', () async {
    expect(
      (await panel('p98')).single['title'],
      'Two distinct consumers required',
    );
    await expectLater(panel('p98', op: 'record', ref: 'old'), denied);
    final manifest = File('${checkout.path}/pubspec.yaml')
      ..writeAsStringSync('name: softwarefactory\n');
    const member = 'packages/shared';
    Directory('${checkout.path}/$member').createSync(recursive: true);
    manifest.copySync('${checkout.path}/$member/pubspec.yaml');
    await commit();
    final source = head, links = {key: checkout.path}, commits = {key: head};
    const consumers = {
      'demobutton': 'demobutton',
      'demoexpenses': 'demoexpenses',
    };
    for (final e in consumers.entries) {
      checkout = Directory('${state.path}/${e.key}')..createSync();
      links[e.key] = checkout.path;
      await git(['init', '-b', 'main']);
      await git([
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/${e.value}.git',
      ]);
      File('${checkout.path}/pubspec.yaml').writeAsStringSync(
        "name: ${app.board.projects[e.key]!['name']}\ndependencies:\n  flutter: {sdk: flutter}\n  softwarefactory: any\n",
      );
      await commit();
      commits[e.key] = head;
    }
    File('${state.path}/checkouts.json').writeAsStringSync(jsonEncode(links));
    expect((await panel('p98')).last['actions'], isEmpty);
    for (final k in consumers.keys) {
      await seed(
        'consumer',
        orderHash({
          'consumer': k,
          'provider': key,
          'consumerHead': commits[k],
          'providerHead': source,
        }),
        {'base': 'passed', 'candidate': 'passed'},
      );
    }
    await seed('api', source, {
      'changes': [
        {'base': 'old'},
      ],
    });
    await seed('migration', 'a', {
      'plan': {
        'package': source,
        'targets': {
          for (final k in consumers.keys) k: {'head': commits[k]},
        },
      },
    });
    const stages = {
      'tests': 'passed',
      'analysis': 'passed',
      'resolution': 'passed',
    };
    expect(
      sdkPairReady({
        'base': stages,
        'target': {...stages, 'build': 'failed'},
      }),
      isFalse,
    );
    await seed('sdk', source, {'base': stages, 'target': stages});
    var id = 0;
    for (final e in commits.entries) {
      id++;
      await app.db.customStatement(
        "INSERT INTO tasks(id,project,title) VALUES(?,?,'pilot')",
        [id, e.key],
      );
      await app.db.customStatement('INSERT INTO work_orders VALUES(?,1,?)', [
        id,
        jsonEncode({'taskRevision': 1, 'sha256': 'signed'}),
      ]);
      await app.db.customStatement(
        "INSERT INTO audit(actor,action,target) VALUES('writer','task.order',?)",
        ['$id/v1'],
      );
      await app.db.customStatement(
        "INSERT INTO order_decisions(task,version,stage,sha,head,actor,verdict,reason,evidence) VALUES(?,1,'review','signed',?,?,'approve','Reviewed','test')",
        [id, e.value, id == 3 ? 'writer' : 'other'],
      );
    }
    expect((await panel('p98')).last['actions'], isEmpty);
    await app.db.customStatement(
      "UPDATE order_decisions SET actor='other' WHERE task=3",
    );
    final card = (await panel('p98')).last;
    expect(card['actions'], isNotEmpty, reason: jsonEncode(card));
    final project = app.board.projects[key]!;
    final original = project['directory'];
    project['directory'] = member;
    expect((await panel('p98')).last['actions'], isEmpty);
    await seed('sdk', '$source:$member', {
      'commit': source,
      'directory': member,
      'base': stages,
      'target': stages,
    });
    final nested = (await panel('p98')).last;
    expect(nested['actions'], isNotEmpty);
    project['directory'] = original;
    final button = card['actions'].single;
    expect(nested['actions'].single['ref'], isNot(button['ref']));
    await expectLater(
      act('p98', button, values: {'Review': 'checked'}),
      denied,
    );
    Future<List<RowData>> review() =>
        act('p98', button, values: {'Review': 'checked', 'Rollback': 'trial'});
    expect((await review()).last['title'], 'writer');
    await app.db.customStatement('UPDATE tasks SET revision=2 WHERE id=2');
    await expectLater(review(), denied);
    expect((await panel('p98')).last['actions'], isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('rehearsal review binds the digest and reviewer to the checkout and redacts viewer evidence', () async {
    final initial = (await panel('rehearsal')).single;
    final hash = 'a' * 64;
    final values = {'SHA256': hash, 'Finding': 'reviewed locally'};
    final submit = initial['actions'].single;
    await expectLater(
      act('rehearsal', submit, values: {...values, 'Evidence': 'one\ntwo'}),
      denied,
    );
    final open = (await act(
      'rehearsal',
      submit,
      values: {...values, 'Evidence': 'proof.zip'},
    )).single;
    expect(open['actions'], hasLength(1));
    expect(open['title'], contains('Cross-check open'));
    final reader = await panel(
      'rehearsal',
      who: {...operator, 'role': 'viewer'},
    );
    expect(jsonEncode(reader), isNot(contains('proof.zip')));
    expect(jsonDecode(reader.single['export']), {'current': true});
    final approve = (await panel(
      'rehearsal',
      who: operator,
    )).single['actions'][1];
    await expectLater(act('rehearsal', approve, values: values), denied);
    await expectLater(
      act(
        'rehearsal',
        approve,
        values: {...values, 'SHA256': 'b' * 64},
        who: operator,
      ),
      denied,
    );
    final reviewed = (await act(
      'rehearsal',
      approve,
      values: values,
      who: operator,
    )).single;
    expect(reviewed['title'], contains('Confirmed'));
    await expectLater(
      act('rehearsal', approve, values: values, who: operator),
      denied,
    );
    expect(
      await app.db.rows(
        "SELECT id FROM operations WHERE kind='rehearsal_history'",
      ),
      hasLength(2),
    );
    await commit();
    expect(
      (await panel('rehearsal')).single['title'],
      contains('No current package'),
    );
  });

  test('all 39 host criteria retain their checks and read-only viewer scope', () async {
    const page = 'proof_hosts';
    final cases = acceptancePacks[page]!['cases'] as List;
    final viewer = {...operator, 'role': 'viewer'};
    final cards = (await panel(page, who: viewer)).skip(1).toList();
    expect(cases, hasLength(39));
    expect(cards, hasLength(cases.length));
    for (final (i, item) in cases.indexed) {
      expect(item['checks'], hasLength(3));
      expect(cards[i], isNot(contains('url')));
      expect(jsonDecode(cards[i]['export'])['case'], item);
      expect(cards[i]['actions'], isEmpty);
    }
    await expectLater(
      panel(page, op: 'record', ref: '44', who: viewer),
      denied,
    );
  });

  test('acceptance preserves five versions and requires independent current account review', () async {
    const page = 'proof_hosts';
    final first = (await panel(page))[1];
    final button = first['actions'].single;
    final data = {
      for (final k in button['fields'].keys) k as String: 'private detail',
    };
    await expectLater(
      act(page, button, values: {...data, 'Evidence': 'one\ntwo'}),
      denied,
    );
    final open = await act(page, button, values: data);
    expect(open[1]['title'], contains('Review pending'));
    expect(open[1]['actions'], isEmpty);
    await expectLater(act(page, button, values: data), denied);
    final review = (await panel(page, who: operator))[1]['actions'].first;
    await expectLater(act(page, review, values: {'Reason': 'self'}), denied);
    final verified = await act(
      page,
      review,
      who: operator,
      values: {'Reason': 'checked'},
    );
    expect(verified[1]['title'], endsWith('confirmed'));
    final export = jsonDecode(verified.first['export']);
    expect(export, containsPair('release', null));
    expect(export['status']['44'], 'confirmed');
    await expectLater(
      act(page, review, who: operator, values: {'Reason': 'Replay'}),
      denied,
    );
    final overview = (await panel('phase_overview')).first;
    expect(overview['title'], contains('1 of 819'));
    expect(overview['export'], isNot(contains('private detail')));
    expect(overview['export'], isNot(contains('writer')));
    var card = verified[1];
    for (var i = 0; i < 5; i++) {
      await act(
        page,
        card['actions'].single,
        values: {...data, 'Evidence': 'trial $i'},
      );
      final reject = (await panel(page, who: operator))[1]['actions'].last;
      card = (await act(
        page,
        reject,
        who: operator,
        values: {'Reason': 'gaps'},
      ))[1];
      expect(card['title'], endsWith('Changes requested'));
    }
    final history = jsonDecode(card['export'])['history'];
    expect(history, hasLength(5));
    expect(history.first['reference'], 'trial 4');
    expect(history.last['reference'], 'trial 0');
    await commit();
    expect((await panel(page))[1]['title'], endsWith('Re-test'));
    await expectLater(act(page, card['actions'].single, values: data), denied);
  }, timeout: const Timeout(Duration(minutes: 2)));
  test(
    'read-only proof priorities isolate project, expiry and checkout drift',
    () async {
      const page = 'phase_review';
      final reader = {...operator, 'role': 'viewer'};
      final now = app.access.now();
      final proof = {
        'phase': 221,
        'commit': head,
        'submitted': now,
        'author': 'writer',
        'scope': 'web',
        'reference': 'private-reference',
        'result': 'private-details',
        'review': {'accepted': true, 'reviewer': 'other'},
      };
      await app.db.customStatement('INSERT INTO operations VALUES(?,?,?,?)', [
        'other',
        page,
        '222',
        jsonEncode([
          {...proof, 'phase': 222},
        ]),
      ]);
      Future<void> check(String status) async {
        final cards = await panel(page, who: reader);
        expect(cards.every((card) => card['actions'].isEmpty), isTrue);
        expect(cards[1]['lines'], hasLength(6));
        final report = jsonDecode(cards.first['export']);
        expect(report, containsPair('release', null));
        expect(report['project'], key);
        expect(report['latest'].keys, ['221']);
        final gaps = {
          for (final row in report['priorities']) row['phase']: row['status'],
        };
        expect(gaps[222], 'open');
        expect(gaps[221], status == 'verified' ? null : status);
        expect(gaps, hasLength(status == 'verified' ? 292 : 293));
        final json =
            (await panel('phase_overview', who: reader)).first['export']
                as String;
        expect(json, isNot(contains('private-')));
        final overview = jsonDecode(json);
        expect(overview, containsPair('release', null));
        expect(overview['entries'], hasLength(819));
        expect(overview['counts'], {'open': 818, status: 1});
      }

      await seed(page, '221', [proof]);
      await check('verified');
      await seed(page, '221', [
        {...proof, 'submitted': now - phaseAge - 1},
      ]);
      await check('expired');
      await commit();
      await check('different commit');
    },
  );

  test(
    'rejected proof returns to the top without authorizing a release',
    () async {
      const page = 'phase_review';
      final submit = (await panel(page)).first['actions'].single;
      await act(
        page,
        submit,
        values: {
          'Phase': '311',
          'Evidence': 'receipt',
          'Observation': 'checked',
          'Environment': 'local',
        },
      );
      final actions =
          (await panel(page, who: operator)).last['actions'] as List;
      final reject = actions.singleWhere((a) => a['op'] == 'reject');
      final result = await act(
        page,
        reject,
        who: operator,
        values: {'Reason': 'repeat'},
      );
      final data = jsonDecode(result.first['export']);
      expect(data['status']['311'], 'Changes requested');
      expect(data['priorities'].first['phase'], 311);
      expect(data, containsPair('release', null));
    },
  );

  test('proof history is independent of lab outputs and renews after checkout drift', () async {
    const page = 'phase_review';
    final reader = {...operator, 'role': 'viewer'};
    await seed('lab', '221', [
      {'phase': 221, 'inputHash': 'example'},
    ]);
    final first = (await panel(page)).first;
    final submit = first['actions'].single;
    expect(first['title'], contains('0 of 293'));
    final data = {
      'Phase': '221',
      'Evidence': 'receipt',
      'Observation': 'first\nsecond',
      'Environment': 'local',
    };
    await expectLater(act(page, submit, who: reader, values: data), denied);
    await expectLater(
      act(page, submit, values: {...data, 'Phase': '501'}),
      denied,
    );
    expect((await act(page, submit, values: data)).last['actions'], isEmpty);
    await expectLater(act(page, submit, values: data), denied);
    final decision = (await panel(page, who: operator)).last['actions'].first;
    await expectLater(act(page, decision, values: {'Reason': 'self'}), denied);
    final result = await act(
      page,
      decision,
      who: operator,
      values: {'Reason': 'Good'},
    );
    expect(result.first['title'], contains('1 of 293'));
    expect(
      (await panel('phase_overview')).first['title'],
      contains('1 of 819'),
    );
    await expectLater(
      act(page, decision, who: operator, values: {'Reason': 'Replay'}),
      denied,
    );
    await commit();
    final changed = await panel(page);
    expect(changed.last['title'], contains('different commit'));
    expect(
      jsonDecode(
        (await act(
          page,
          changed.first['actions'].single,
          values: data,
        )).last['export'],
      ),
      hasLength(2),
    );
  });

  group('candidate decision', () {
    late RowData data, web, cost, rehearsal;
    late int now;
    late String ref;
    Future<RowData> visit([
      String op = '',
      RowData who = user,
      String? input,
    ]) async {
      final cards = await panel(
        'final_decision',
        who: who,
        op: op,
        ref: ref,
        values: op == 'propose'
            ? {'JSON': input ?? jsonEncode(data)}
            : {'Reason': 'reviewed'},
      );
      if (cards.first['actions'].isNotEmpty)
        ref = cards.first['actions'].first['ref'];
      return jsonDecode(cards.first['export']);
    }

    setUp(() async {
      for (final name in ['install', 'operations']) {
        File('${checkout.path}/$name.md').writeAsStringSync('Instructions');
      }
      await commit();
      await app.db.customStatement(
        "INSERT INTO accounts VALUES('other','other','operator',?,1,X'00',X'00')",
        [
          jsonEncode([key]),
        ],
      );
      now = app.access.now();
      String stamp(int offset) => DateTime.fromMillisecondsSinceEpoch(
        (now + offset) * 1000,
        isUtc: true,
      ).toIso8601String();
      web = {
        'commit': head,
        'mode': 'real',
        'passed': true,
        'reference': 'run',
        'limits': 'fixture',
        'rollback': 'restore',
        'rollbackTested': true,
        'risks': [],
        'checkedAt': stamp(-15),
        'validUntil': stamp(1200),
      };
      cost = {
        'sample': 'notes',
        'workMinutes': 10,
        'waitMinutes': 2,
        'reworkMinutes': 1,
      };
      final criteria = [221];
      data = {
        'schema': 'factory.candidate.v1',
        'commit': head,
        'decision': 'release',
        'rationale': 'private',
        'installationGuide': 'install.md',
        'operationsGuide': 'operations.md',
        'phase500': cost,
        'current': {...cost, 'waitMinutes': 1},
        'platforms': {'web': web},
        'required': ['web'],
        'criteria': criteria,
        'scopeReason': 'isolated fixture',
        'reviewer': 'injected',
      };
      final base = {
        'author': 'first',
        'commit': head,
        'time': now,
        'review': {'actor': 'second', 'time': now, 'accepted': true},
      };
      rehearsal = {...base, 'sha256': 'b' * 64};
      await seed('rehearsal', 'latest', rehearsal);
      await seed('phase_review', '221', [
        {
          ...base,
          'phase': 221,
          'submitted': now,
          'review': {'reviewer': 'second', 'accepted': true, 'at': now},
        },
      ]);
      for (final e in acceptancePacks.entries) {
        final item = (e.value['cases'] as List).first;
        final n = item['phase'];
        criteria.add(n);
        await seed(e.key, '$n', [
          {
            ...base,
            'phase': n,
            'issue': item['issue'],
            'contract': orderHash(item),
          },
        ]);
      }
      ref = '';
      await visit();
    });
    test('bind independent reviews to author, signed scope, manuals and approved targets', () async {
      final record = await visit('propose');
      expect(record['record']['candidate'], isNot(contains('reviewer')));
      expect(record['assessment']['delta']['totalMinutes'], -1);
      await expectLater(visit('endorse'), denied);
      await expectLater(visit('release'), denied);
      final approval = (await visit('endorse', operator))['assessment'];
      expect(approval['ready'], true, reason: jsonEncode(approval['blockers']));
      await expectLater(visit('release', operator), denied);
      final released = await visit('release');
      expect(released['record']['final']['approved'], ['web']);
      await expectLater(visit('stop'), denied);
      final summary = await visit('', {...operator, 'role': 'viewer'});
      expect(summary, isNot(contains('record')));
      expect(jsonEncode(summary), isNot(contains('private')));
      await seed('rehearsal', 'latest', {...rehearsal, 'sha256': 'c' * 64});
      expect((await visit())['status'], startsWith('Historical'));
      await commit();
      expect((await visit())['status'], 'No current proposal');
    });
    test('missing platform, guides, stage and unresolved risks block release but permit rework', () async {
      data['required'].add('windows');
      data['criteria'].remove(221);
      data['operationsGuide'] = 'absent.md';
      web.addAll({
        'rollbackTested': false,
        'risks': [
          {'owner': 'absent', 'state': 'open'},
        ],
      });
      final assessment = (await visit('propose'))['assessment'];
      expect(
        assessment['blockers'],
        containsAll([
          'web-risk-1-account',
          'operationsGuide-file',
          'stage-208',
        ]),
      );
      expect(assessment['platforms'][0]['blockers'], [
        'rollback',
        'risk-1-owner-or-reference',
        'risk-1-unresolved',
      ]);
      expect(assessment['platforms'][1]['blockers'], ['platform-missing']);
      await expectLater(visit('release'), denied);
      expect((await visit('rework'))['record']['final']['approved'], isEmpty);
    });
    test(
      'changed evidence and disabled reviewer invalidate the prior decision',
      () async {
        await visit('propose');
        await visit('endorse', operator);
        await app.db.customStatement(
          "UPDATE accounts SET enabled=0 WHERE name='other'",
        );
        await expectLater(visit('release'), denied);
        expect(
          (await visit())['assessment']['blockers'],
          contains('review-stale'),
        );
        await app.db.customStatement(
          "UPDATE accounts SET enabled=1 WHERE name='other'",
        );
        await seed('rehearsal', 'latest', {...rehearsal, 'sha256': 'c' * 64});
        await expectLater(visit('release'), denied);
        expect(
          (await visit())['assessment']['blockers'],
          contains('review-stale'),
        );
        await expectLater(visit('release'), denied);
        expect((await visit('stop'))['record']['final']['approved'], isEmpty);
      },
    );
    test(
      'reject invalid documents and require 822 checks by default',
      () async {
        await expectLater(
          visit('propose', user, '{"commit":1,"commit":2}'),
          denied,
        );
        await expectLater(
          visit('propose', user, jsonEncode({...data, 'commit': '0' * 40})),
          denied,
        );
        data.remove('criteria');
        final result = (await visit('propose'))['assessment'];
        expect(result['proof']['checks'], hasLength(822));
        expect(result['blockers'], contains('phase-990'));
        await expectLater(visit('release'), denied);
      },
    );
    test(
      'expired records and negative reviews cannot authorize a candidate',
      () async {
        final row = jsonDecode(
          (await app.db.rows(
            "SELECT body FROM operations WHERE kind='proof_hosts' AND id='44'",
          )).single['body'],
        ).first;
        row['time'] = now - 31 * 86400;
        await seed('proof_hosts', '44', [row]);
        expect(
          (await visit(
            'propose',
          ))['assessment']['proof']['checks'].first['status'],
          'expired',
        );
        await visit('reject', operator);
        await expectLater(visit('release'), denied);
      },
    );
    test('offline audit validates exact costs, reviewer, expiry, duplicates and date normalization', () {
      final clock = DateTime.fromMillisecondsSinceEpoch(
        now * 1000,
        isUtc: true,
      );
      data.addAll({'owner': 'writer', 'reviewReference': 'checked'});
      RowData audit() => auditCandidate(data, head, clock);
      expect(audit()['evidenceComplete'], true);
      expect(audit()['release'], isNull);
      expect(jsonEncode(audit()), isNot(contains('private')));
      data.addAll({
        'reviewer': ' WRITER ',
        'current': {...cost, 'waitMinutes': true},
      });
      expect(audit()['globalBlockers'], [
        'independent-review',
        'cost-comparison',
      ]);
      web.addAll({
        'mode': 'simulation',
        'commit': 'b' * 40,
        'validUntil': clock.toIso8601String(),
      });
      expect(audit()['platforms'].first['blockers'], [
        'commit',
        'test',
        'expired-or-future',
      ]);
      web['validUntil'] = '2027-02-31T12:00:00Z';
      expect(audit()['platforms'].first['blockers'], contains('time'));
      data['required'].add('web');
      expect(audit, throwsFormatException);
    });
  });

  group('reference preflight', () {
    final factory = Directory('../..').absolute;
    late RowData plan;
    setUp(() {
      plan = jsonDecode(
        File('${factory.path}/config/reference-projects.json')
            .readAsStringSync(),
      );
      for (final e in plan.entries) {
        e.value['owner'] = 'team-${e.key}';
      }
    });
    test('plan and local mode check distinct ownership, approved data, git manifests and registered apps', () async {
      expect(referenceGaps(plan), isEmpty);
      plan['app'].addAll({'owner': 'TEAM-PACKAGE', 'dataset': 'approved'});
      expect(
        referenceGaps(plan),
        containsAll(['package.owner duplicate', 'app.approval missing']),
      );
      expect(
        referenceFixture({'dataset': 'synthetic', 'fixture': 'Ü😀'}),
        'be0e4d42ff6417fe09fbe07a5a3b448ea4ac2d573b827b990fe0ead58e811136',
      );
      expect(
        () => referenceGaps({...plan, 'unknown': {}}),
        throwsFormatException,
      );
      await manifests();
      expect((await inspectReferenceApp(checkout, 'ui'))['package'], 'portal');
      await expectLater(
        inspectReferenceApp(checkout, '../ui'),
        throwsFormatException,
      );
      await git([
        'remote',
        'set-url',
        'origin',
        'https://github.com/sample_apps/demoexpenses.git',
      ]);
      File('${checkout.path}/pubspec.yaml').writeAsStringSync(
        'name: demoexpenses\ndependencies: {flutter: {sdk: flutter}}\n',
      );
      await commit();
      plan['app'].addAll({
        'commit': head,
        'owner': 'team-app',
        'approval': 'approved',
      });
      File('${state.path}/plan.json').writeAsStringSync(jsonEncode(plan));
      final args = ['plan', '--app', 'repo', '--plan', 'plan.json'];
      expect((await referenceCommand(factory, state, args)).$1, 0);
      File('${checkout.path}/local.txt').writeAsStringSync('test');
      final changes = await referenceCommand(factory, state, args);
      expect(changes.$1, 1);
      expect(jsonDecode(changes.$2!)['app']['blockers'], ['Local changes']);
      await git([
        'remote',
        'set-url',
        '--push',
        'origin',
        'https://github.com/sample_apps/bad.git',
      ]);
      await expectLater(
        referenceCommand(factory, state, args),
        throwsA(isA<CheckFailure>()),
      );
    });
    test('pinned Git objects validate shared interfaces, native Windows entry and size', () async {
      void write(String path, String text) {
        File('${checkout.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(text);
      }

      write('pubspec.yaml', 'name: windows_sample\n');
      write('windows/runner/main.cpp', 'int wWinMain(){}');
      write('lib/main.dart', 'void main(){}');
      const common = 'packages/url_launcher/url_launcher_';
      for (final role in ['platform_interface', 'web', 'windows']) {
        write(
          '$common$role/pubspec.yaml',
          'name: url_launcher_$role\ndependencies: {url_launcher_platform_interface: any}\n',
        );
      }
      await commit();
      final old = head;
      await verifyReferenceTree(checkout, 'monorepo', head);
      await verifyReferenceTree(checkout, 'windows', head);
      write('lib/main.dart', 'a' * 262145);
      write('${common}web/pubspec.yaml', 'name: url_launcher_web\n');
      await verifyReferenceTree(checkout, 'windows', head);
      await commit();
      await expectLater(
        verifyReferenceTree(checkout, 'windows', old),
        throwsFormatException,
      );
      await expectLater(
        verifyReferenceTree(checkout, 'windows', head),
        throwsFormatException,
      );
      await expectLater(
        verifyReferenceTree(checkout, 'monorepo', head),
        throwsFormatException,
      );
    });
    test('reference capture hides paths and owners, blocks changed pins and preserves previously written files', () async {
      Future<RowData> capture(String host) => captureReferences(
        factory,
        host,
        {for (final key in plan.keys) key: state},
        state,
        plan,
      );
      final one = await capture('first'), two = await capture('second');
      expect(jsonEncode(one), isNot(contains(state.path)));
      expect(jsonEncode(one), isNot(contains('team-')));
      for (final row in one['rows'].values) {
        expect(
          row['blockers'],
          containsAll(['dart missing', 'Source missing or deviating']),
        );
      }
      expect(() => compareReferences(one, one, plan), throwsFormatException);
      one['rows']['app']['fixture'] = 'changed';
      one['rows']['app']['sdk']['dart'] = '3.11.0';
      final changed = compareReferences(one, two, plan)['rows']['app'];
      expect(changed['changed'], ['fixture', 'sdk']);
      expect(changed['owner'], 'team-app');
      one['rows']['app']['elapsed_us'] = false;
      expect(() => compareReferences(one, two, plan), throwsFormatException);
      final args = [
        'capture',
        '--host',
        'sample',
        '--out',
        'result.json',
        '--sdk',
        '.',
        for (final role in plan.keys) ...['--$role', '.'],
      ];
      expect((await referenceCommand(factory, state, args)).$1, 1);
      final file = File('${state.path}/result.json'),
          before = file.readAsStringSync();
      await expectLater(
        referenceCommand(factory, state, args),
        throwsA(anything),
      );
      expect(file.readAsStringSync(), before);
      plan['windows']['commit'] = 'main';
      await expectLater(capture('host'), throwsFormatException);
      final archive = File('${state.path}/path-1.9.1.tar.gz')
        ..writeAsStringSync('invalid');
      await expectLater(
        mirrorReference(state, offline: false),
        throwsFormatException,
      );
      expect(archive.readAsStringSync(), 'invalid');
    });
    test('cross-host acceptance compares setup reports, terminal output contracts and distinct Flutter builds', () {
      const terminal = {
        'schema': cliSchema,
        'project': 'test',
        'arguments': ['probe'],
        'effect': 'read',
        'code': 0,
        'hint': 'ok',
      };
      final report = {
        'hosts': [
          for (final host in ['a', 'b'])
            {
              'host': host,
              'schema': referenceSchema,
              'gaps': [],
              'rows': {
                for (final key in plan.keys)
                  key: {
                    'project': key,
                    'source': 'head',
                    'fixture': 'test',
                    'sdk': {'dart': '3.14.4'},
                    'blockers': [],
                  },
              },
            },
        ],
        'setup': [
          for (final name in ['server', 'windows'])
            {
              'host': name,
              'schema': 'softwarefactory.setup.v1',
              'checks': [
                for (final id in ['profile', 'board', 'reports'])
                  {'id': id, 'state': 'ok'},
              ],
            },
        ],
        'terminal': {
          for (final name in ['cli', 'web', 'windows']) name: {...terminal},
        },
        'builds': [
          for (final version in ['a', 'b'])
            {
              'step': 'build',
              'code': 0,
              'sdk': {'flutter': version},
            },
        ],
      };
      expect(assessReferences(report), {'blockers': [], 'release': null});
      final copy = jsonDecode(jsonEncode(report));
      copy['builds'].last['sdk']['flutter'] = 'a';
      copy['terminal']['windows']['code'] = 3;
      copy['hosts'].last['rows']['app']['source'] = 'different';
      expect(assessReferences(copy)['blockers'], [
        'Derogation · app',
        'CLI-Diagnose different',
        'Two different successful builds required',
      ]);
    });
  });

  group('starter templates', () {
    late RowData sample;
    late File template;
    const options = {
      'Package': 'my_notes',
      'Organization': 'org.example',
      'Platforms': 'ios, android',
      'Features': 'tests, routing',
    };
    setUp(() {
      sample = {
        'name': 'Notes',
        'version': '1.0.0',
        'source': 'Local',
        'license': 'MIT',
        'platforms': ['ios', 'android', 'web'],
        'features': ['routing', 'offline', 'tests'],
        'files': {
          'lib/a.dart': '{{package}}',
          'README.md': 'Hello',
          'lib/Missing.dart': '{{organization}}',
          'secret.txt': 'local body',
        },
      };
      template = File('${state.path}/templates/$key/v1/template.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(sample));
    });
    test('rejects unsafe paths, casing, file ancestors, SDK names and unsupported options', () {
      for (final files in [
        {'CON.txt': 'a'},
        {'a.': 'a'},
        {'../x': 'a'},
        {'a': 'a', 'A': 'b'},
        {'a': 'a', 'A/b': 'b'},
        {'lib\\bad': 'a'},
        {'a//b': 'a'},
      ]) {
        expect(
          () => starterTemplate(jsonEncode({...sample, 'files': files})),
          denied,
        );
      }
      for (final change in [
        {'Package': 'abstract'},
        {'Package': 'bad__name'},
        {'Organization': 'one'},
        {'Features': 'routing,routing'},
        {'Features': 'untrusted'},
        {'Platforms': 'linux'},
        {'extra': 'field'},
      ]) {
        expect(() => starterPlan({...options, ...change}, sample), denied);
      }
      expect(starterIds(starterPlan(options, sample)), {
        'dart': 'my_notes',
        'android': 'org.example.my_notes',
        'ios': 'org.example.myNotes',
      });
    });
    test('keeps content and other account drafts private, identifies conflicts without writing', () async {
      final start = await panel('starters');
      expect(start, hasLength(3));
      expect(jsonEncode(start), isNot(contains('local body')));
      final save = start.last['actions'].single;
      final design = await act('starters', save, values: options);
      expect((await panel('starters', who: operator)), hasLength(3));
      final viewer = {...operator, 'role': 'viewer'};
      expect((await panel('starters', who: viewer)), hasLength(2));
      await expectLater(
        act('starters', save, values: options, who: viewer),
        denied,
      );
      final diff = design
          .singleWhere((c) => c['title'].startsWith('File Preview'))['actions']
          .single;
      File('${checkout.path}/lib/a.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('my_notes');
      File('${checkout.path}/readme.md').writeAsStringSync('old');
      if (!Platform.isWindows)
        Link('${checkout.path}/secret.txt').createSync(template.path);
      final before = await git(['status', '--porcelain']);
      final files = jsonDecode(
        (await act('starters', diff)).last['export'],
      )['files'];
      final map = {for (final f in files) f['path']: f['state']};
      expect(map['lib/a.dart'], 'identical');
      expect(map['README.md'], 'Conflict');
      expect(map['lib/Missing.dart'], 'new');
      if (!Platform.isWindows) expect(map['secret.txt'], 'locked');
      expect(await git(['status', '--porcelain']), before);
      final changed = await act(
        'starters',
        save,
        values: {...options, 'Package': 'demoexpenses'},
      );
      final ids = changed
          .singleWhere((c) => c['title'] == 'Proposed identifiers')['actions']
          .single;
      final comparison = (await act(
        'starters',
        ids,
      )).singleWhere((c) => c['title'] == 'Registry identifiers');
      expect(comparison['export'], contains('demoexpenses · dart'));
      await expectLater(act('starters', diff), denied);
      template.writeAsStringSync(jsonEncode({...sample, 'version': '2.0.0'}));
      await expectLater(act('starters', save, values: options), denied);
    });
    test(
      'caps catalog size, rejects linked files and skips excessive manifests',
      () async {
        final dir = template.parent.parent;
        template.writeAsStringSync(' ' * 131073);
        expect(
          (await panel('starters')).single['lines'].first,
          '0 Templates · 1 invalid or linked',
        );
        if (!Platform.isWindows) {
          template.writeAsStringSync(jsonEncode(sample));
          final result = await Process.run('ln', [
            template.path,
            '${state.path}/linked',
          ]);
          expect(result.exitCode, 0);
          expect(
            (await panel('starters')).single['lines'].first,
            '0 Templates · 1 invalid or linked',
          );
        }
        for (var i = 0; i < 64; i++) {
          Directory('${dir.path}/extra$i').createSync();
        }
        await expectLater(panel('starters'), denied);
      },
    );
  });
  test('lab examples, project history cap, independent token check and operator scope', () async {
    const page = 'lab221';
    final viewer = {...operator, 'role': 'viewer'};
    final tools = await panel(page, who: viewer);
    expect(tools, hasLength(11));
    expect(tools[1]['actions'], isEmpty);
    final sample = await panel(page, op: 'sample', ref: '223', who: operator);
    final example = sample.singleWhere((r) => r['title'] == 'Example');
    expect(jsonDecode(example['export'])['example'], isTrue);
    expect(example['actions'], isEmpty);
    expect(await panel(page), hasLength(11));
    await expectLater(panel(page, op: 'sample', ref: '231'), denied);
    await expectLater(
      panel(page, op: 'sample', ref: '223', who: viewer),
      denied,
    );
    await expectLater(
      panel(
        page,
        op: 'evaluate',
        ref: '223',
        values: {'Enter JSON': '{"edges":[],"edges":[]}'},
      ),
      denied,
    );
    for (var i = 1; i <= 11; i++) {
      final preview = await panel(
        page,
        op: 'evaluate',
        ref: '223',
        values: {
          'Enter JSON': jsonEncode({
            'edges': [
              ['app', 'app', i],
            ],
          }),
        },
        who: operator,
      );
      final action = preview
          .singleWhere((r) => r['title'] == 'Preview')['actions']
          .single;
      await expectLater(
        act(page, action, values: {'Enter JSON': '{"edges":[]}'}),
        denied,
      );
      await act(page, action, who: operator);
      if (i == 11) await act(page, action, who: operator);
    }
    final rows = await panel(page, who: viewer);
    final saved = jsonDecode(
      rows.singleWhere((r) => r['title'] == 'Saved results · 223')['export'],
    );
    expect(saved, hasLength(10));
    expect(saved.first['actor'], 'other');
    expect(saved.first['result'].single.single.last, 11);
    expect(saved.last['result'].single.single.last, 2);
  });
  group('committed Flutter scan', () {
    void write(String name, String value) {
      File('${checkout.path}/app/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync(value);
    }

    Future<RowData> inspect() async {
      final cards = await panel(
        'flutter_scan',
        op: 'scan',
        values: {'Package': 'app/pubspec.yaml'},
        who: operator,
      );
      final data = jsonDecode(cards.last['export']);
      expect(cards.last['lines'].last, 'SHA-256 · ${orderHash(data)}');
      return data;
    }

    test('complete Python report, no worktree text, relative paths and role checks', () async {
      final sample = jsonDecode(
        File('test/fixtures/scan.json').readAsStringSync(),
      );
      for (final entry in (sample['files'] as Map).entries) {
        write(entry.key, entry.value);
      }
      await commit();
      write('lib/b.dart', sample['change']);
      await commit();
      write('lib/b.dart', 'uncommitted');
      final result = await inspect();
      expect(result, {...sample['result'], 'commit': head});
      expect(
        jsonEncode(result),
        isNot(
          anyOf(
            contains('uncommitted'),
            contains('secret'),
            contains('private_dir'),
          ),
        ),
      );
      await expectLater(
        panel(
          'flutter_scan',
          op: 'scan',
          values: {'Package': '../pubspec.yaml'},
        ),
        denied,
      );
      await expectLater(
        panel(
          'flutter_scan',
          op: 'scan',
          values: {'Package': 'app/pubspec.yaml'},
          who: {...operator, 'role': 'viewer'},
        ),
        denied,
      );
    });
    test('broad fallback, oversized and linked blobs, Android permissions and invalid DTD', () async {
      const path = 'android/app/src/main/AndroidManifest.xml';
      write('pubspec.yaml', 'name: app');
      write('lib/demo.dart', 'void main(){}');
      write('test/demo_test.dart', 'void main(){}');
      write(path, '<manifest/>');
      await commit();
      write('lib/huge.dart', 'x' * 262145);
      if (!Platform.isWindows)
        Link('${checkout.path}/app/lib/linked.dart').createSync('demo.dart');
      write('local.properties', 'host-path');
      write(
        path,
        '<manifest xmlns:a="http://schemas.android.com/apk/res/android"><uses-permission a:name="android.permission.CAMERA"/></manifest>',
      );
      await commit();
      final data = await inspect();
      expect(data['androidAdded'], [
        'uses-permission:android.permission.CAMERA',
      ]);
      expect(data['skipped'], [
        'lib/huge.dart',
        if (!Platform.isWindows) 'lib/linked.dart',
      ]);
      expect(data['suggested'], ['test/demo_test.dart']);
      expect(data['exportWarnings'], ['app/local.properties']);
      write(path, '<!DOCTYPE manifest><manifest/>');
      await commit();
      await expectLater(inspect(), denied);
    });
  });

  test('repeated unsolved reports expose only the current guide template to operators', () async {
    const row = <String, dynamic>{
      'key': 'plugin',
      'result': 'Continue to be open',
      'revision': 1,
      'note': 'private-diagnostic-value',
    };
    Future<List<RowData>> templates({RowData account = operator}) async => [
      for (final card in await panel('p99', who: account))
        if (card['title'] == 'Template for queries · plugin') card,
    ];
    await seed('guide_result', 'first', row);
    await seed('guide_result', 'fixed', {...row, 'result': 'Solvent'});
    await seed('guide_result', 'old', {...row, 'revision': 0});
    expect(await templates(), isEmpty);
    await seed('guide_result', 'second', row);
    final card = (await templates()).single;
    final export = jsonDecode(card['export']);
    expect(export['reports'], 2);
    expect(export['topic'], 'plugin');
    expect(export['revision'], 1);
    expect(export['questions'], hasLength(3));
    expect(
      jsonEncode(await panel('p99')),
      isNot(contains('private-diagnostic-value')),
    );
    expect(await templates(account: {...operator, 'role': 'viewer'}), isEmpty);
  });
}
