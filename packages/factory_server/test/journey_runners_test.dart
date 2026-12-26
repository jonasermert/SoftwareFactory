import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/journey_runners.dart';
import 'package:factory_reports/lab.dart' show journeyDigest;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late String exe;
  late File plan, fixture;
  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('journey runner ');
    exe = '${root.path}/adapter${Platform.isWindows ? ".exe" : ""}';
    final built = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      'test/fixtures/journey.dart',
      '-o',
      exe,
    ]);
    expect(built.exitCode, 0, reason: '${built.stderr}');
    fixture = File('${root.path}/fixture.json')
      ..writeAsStringSync('{"tap":"ready","click":"ready","error":"blocked"}');
    plan = File('${root.path}/input.json');
  });
  tearDownAll(() => root.deleteSync(recursive: true));

  void prepare({
    String action = 'click',
    bool shared = false,
    bool missing = false,
    bool windows = false,
  }) {
    plan.writeAsStringSync(
      jsonEncode({
        'commit': 'a' * 40,
        'api': 'v2',
        'fixture': sha256.convert(fixture.readAsBytesSync()).toString(),
        'targets': {
          'web': {'account': 'fixture-one'},
          if (windows) 'windows': {'account': 'fixture-win'},
          'desktop': {'account': shared ? 'fixture-one' : 'fixture-two'},
        },
        'steps': [
          {
            'name': 'open',
            'expected': 'ready',
            'actions': {
              'web': action,
              if (windows) 'windows': 'click',
              if (!missing) 'desktop': 'tap',
            },
          },
          {
            'name': 'blocked',
            'expected': 'blocked',
            'actions': {
              'web': 'error',
              'desktop': 'error',
              if (windows) 'windows': 'error',
            },
          },
        ],
      }),
    );
  }

  Future<Map> run() => runJourney(plan, fixture, ['web=$exe', 'desktop=$exe']);

  test('two independent processes receive the same fixture and only their own actions', () async {
    prepare();
    final result = await run();
    expect(result['complete'], true);
    expect(result['dispatch'], {'web': 'received', 'desktop': 'received'});
    expect(result['retry'], isEmpty);
    expect(jsonEncode(result), isNot(contains('fixture-one')));
    expect(jsonEncode(result), isNot(contains(root.path)));
  });
  test(
    'a missing platform or a differing state stays open and can be retried',
    () async {
      prepare(action: 'error');
      final result = await runJourney(plan, fixture, ['web=$exe']);
      expect(result['complete'], false);
      expect(result['targets']['web']['first'], 'open');
      expect(result['dispatch']['desktop'], 'unassigned');
      expect(result['retry'], ['web', 'desktop']);
      prepare(windows: true);
      final missing = await run();
      expect(missing['complete'], false);
      expect(missing['retry'], ['windows']);
      expect(missing['targets']['windows']['state'], 'missing');
      prepare(missing: true);
      expect((await run())['dispatch']['desktop'], 'unsupported');
    },
  );
  test(
    'a demo binds both examples to the reviewed goal, target and bytes',
    () async {
      prepare();
      final base = jsonDecode(plan.readAsStringSync()) as Map;
      final approvals = File('${root.path}/reviews.json');
      final goal = {
        'id': 'open',
        'position': 1,
        'issues': [1067],
        'journey': 'task',
        'criterion': 'Ready when available',
        'demo': 'Open the card',
        'negative': 'Blocked on error',
        'scope': {
          for (final k in ['commit', 'fixture', 'targets', 'api']) k: base[k],
        },
        'examples': [
          {
            'input': {
              'case': 'positive',
              'actions': {'web': 'click', 'desktop': 'tap'},
            },
            'output': 'ready',
          },
          {
            'input': {
              'case': 'negative',
              'actions': {'web': 'error', 'desktop': 'error'},
            },
            'output': 'blocked',
          },
        ],
      };
      void write(Map entry, {bool review = false}) {
        plan.writeAsStringSync(
          jsonEncode({
            'issues': [1067],
            'steps': [entry],
          }),
        );
        if (review)
          approvals.writeAsStringSync(
            jsonEncode({'open': journeyDigest(entry)}),
          );
      }

      Future<Map> execute() => runJourney(plan, fixture, [
        'web=$exe',
        'desktop=$exe',
      ], approvals: approvals);
      write({...goal, 'criterion': ''}, review: true);
      await expectLater(execute(), throwsFormatException);
      write(goal);
      await expectLater(execute(), throwsFormatException);
      write(goal, review: true);
      final passed = await execute();
      expect(passed['complete'], true);
      expect(passed['evidence'].single['revision'], journeyDigest(goal));
      expect(passed['evidence'].single['demonstrated'], true);
      expect(jsonEncode(passed), isNot(contains('fixture-one')));
      write({...goal, 'negative': 'Another expectation'});
      await expectLater(execute(), throwsFormatException);
      final wrong = jsonDecode(jsonEncode(goal));
      wrong['examples'].last['output'] = 'unavailable';
      write(wrong, review: true);
      final failed = await execute();
      expect(failed['complete'], false);
      expect(failed['evidence'].single['demonstrated'], false);
      expect(failed['targets']['web']['first'], 'open.negative');
      wrong['examples'].last['input']['actions']['web'] = 'click';
      write(wrong, review: true);
      await expectLater(execute(), throwsFormatException);
    },
  );

  test('failed or unbound outputs cannot mask a passing sibling', () async {
    for (final action in [
      'replay',
      'wrongTarget',
      'corrupt',
      'fail',
      'flood',
    ]) {
      prepare(action: action);
      final result = await run();
      expect(result['dispatch']['web'], 'failed');
      expect(result['targets']['desktop']['state'], 'passed');
      expect(result['retry'], ['web']);
      expect(jsonEncode(result), isNot(contains('private-log')));
    }
    prepare(action: 'timeout');
    final timed = await runJourney(plan, fixture, [
      'web=$exe',
    ], timeout: const Duration(seconds: 1));
    expect(timed['dispatch']['web'], 'timeout');
    expect(timed['complete'], false);
  });
  test('reject fixture drift, reused accounts and duplicate or unexpected assignments before launch', () async {
    prepare(shared: true);
    await expectLater(run(), throwsFormatException);
    prepare();
    for (final bad in [
      ['web=$exe', 'web=$exe'],
      ['unknown=$exe'],
      ['web=relative'],
      <String>[],
    ]) {
      await expectLater(runJourney(plan, fixture, bad), throwsFormatException);
    }
    final changed = File('${root.path}/changed')..writeAsStringSync('{}');
    await expectLater(
      runJourney(plan, changed, ['web=$exe']),
      throwsFormatException,
    );
  });
}
