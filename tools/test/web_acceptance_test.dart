import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart'
    show acceptanceSummary, writeWebAcceptance;
import 'package:test/test.dart';

import '../web_acceptance.dart';
import '../web_manifest.dart';

const revisionA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const revisionB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

class Runner extends WebAcceptance {
  Runner(super.root, Execute run, {super.reference}) : super(command: run);
  final Map<String, String?> tools = {
    for (final tool in [
      'python',
      'git',
      'node',
      'npm',
      'playwright',
      'docker',
      'buildx',
    ])
      tool: '1.0',
  };
  final steps = <String>[];
  Revision start = (sha: revisionA, clean: true);
  Revision? finish;
  int visits = 0;
  @override
  Future<Revision> revision() async => visits++ == 0 ? start : finish ?? start;
  @override
  Future<Map<String, String?>> versions() async => tools;
  @override
  Future<Outcome> http() async {
    steps.add('http');
    return (status: 'passed', reason: 'OK');
  }

  @override
  Future<Outcome> browser(String name) async {
    steps.add(name);
    return (status: 'passed', reason: 'OK');
  }
}

void main() {
  late Directory temp;
  late Runner runner;
  late List<List<String>> calls;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('reference report ');
    calls = [];
    runner = Runner(temp, (args, cwd, seconds) async {
      calls.add(args);
      return '';
    });
  });
  tearDown(() async => temp.delete(recursive: true));

  void prepareFlutter(String script) {
    Directory('${temp.path}/.git').createSync();
    File('${temp.path}/VERSION').writeAsStringSync('1.0');
    final web = Directory('${temp.path}/apps/factory_dashboard/build/dart-web');
    for (final name in requiredFlutterAssets) {
      File('${web.path}/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync(name == 'main.dart.js' ? script : name);
    }
    File(
      '${web.path}/version.json',
    ).writeAsStringSync('{"package_name":"factory_dashboard","version":"1.0"}');
  }

  test('Flutter reports never launch the compatibility toolchain', () async {
    final candidate = FlutterAcceptance(
      temp,
      command: (args, cwd, timeout) async {
        calls.add(args);
        if (args.contains('--machine')) return '{"frameworkVersion":"3.50.4"}';
        if (args.contains('rev-parse')) return revisionA;
        if (args.contains('status')) return '';
        return '1.0';
      },
    );
    final tools = await candidate.versions();
    expect(
      tools.keys,
      unorderedEquals([
        'git',
        'dart',
        'flutter',
        'docker',
        'buildx',
        'playwright',
      ]),
    );
    expect(tools['flutter'], '3.50.4');
    expect(
      calls.map((args) => args.first),
      everyElement(isIn(['git', 'docker', 'flutter', 'flutter.bat'])),
    );
    prepareFlutter('initial');
    await candidate.build();
    calls.clear();
    for (final arch in ['amd64', 'arm64']) {
      await candidate.container(arch, revisionA);
    }
    expect(calls.map((a) => a[3]), ['web-amd64', 'pi-arm64']);
    for (final args in calls) {
      expect(
        args,
        containsAllInOrder([
          'tools/container_acceptance.dart',
          '--mode',
          'emulated',
          '--isolated',
        ]),
      );
    }
    await expectLater(
      candidate.container('amd64', null),
      throwsFormatException,
    );
    await expectLater(
      candidate.container('unknown', revisionA),
      throwsFormatException,
    );
    expect(calls, hasLength(2));
  });

  test(
    'a second valid build cannot replace the original during acceptance',
    () async {
      var changed = false;
      late FlutterAcceptance replacement;
      Future<String> command(
        List<String> args,
        Directory cwd,
        int timeout,
      ) async {
        if (args.contains('rev-parse')) return revisionA;
        if (args.contains('tools/container_acceptance.dart')) {
          calls.add(args);
          prepareFlutter('second');
          await replacement.build();
          changed = true;
        }
        return '';
      }

      final candidate = FlutterAcceptance(temp, command: command);
      replacement = FlutterAcceptance(temp, command: command);
      prepareFlutter('first');
      await candidate.build();
      await expectLater(
        candidate.container('amd64', revisionB),
        throwsStateError,
      );
      expect(calls, isEmpty);
      await expectLater(
        candidate.container('amd64', revisionA),
        throwsStateError,
      );
      expect(changed, isTrue);
      // Even if all original assets return, an unstamped build is distinct.
      prepareFlutter('first');
      await expectLater(
        candidate.container('arm64', revisionA),
        throwsStateError,
      );
      prepareFlutter('second');
      await replacement.build();
      await expectLater(
        candidate.container('arm64', revisionA),
        throwsStateError,
      );
      await expectLater(candidate.browser('chromium'), throwsStateError);
      expect(calls, hasLength(1));
    },
  );

  test('incomplete v2 report without Flutter never attempts browser or image builds', () async {
    final candidate = FlutterAcceptance(
      temp,
      command: (args, cwd, timeout) async {
        calls.add(args);
        if (args.contains('--machine'))
          throw const FormatException('unavailable');
        return '1.0';
      },
    );
    final report = await candidate.run();
    expect(report['schema'], 'softwarefactory.web-acceptance.v2');
    expect(report['checks']['build']['status'], 'missing');
    for (final key in [
      'http',
      'chromium',
      'firefox',
      'webkit',
      'amd64',
      'arm64',
    ]) {
      expect(report['checks'][key]['status'], 'skipped');
    }
    expect(acceptanceSummary(report, null)['accepted'], isFalse);
    expect(calls.expand((a) => a), isNot(contains('build')));
  });

  test(
    'two local builds without publication and a seven-check compatible report',
    () async {
      final report = await runner.run();
      expect(acceptanceSummary(report, revisionA)['accepted'], true);
      expect(acceptanceSummary(report, revisionB)['accepted'], false);
      expect(runner.steps, ['http', 'chromium', 'firefox', 'webkit']);
      final images = calls.where((args) => args.contains('buildx'));
      expect(images.map((args) => args[4]), ['linux/amd64', 'linux/arm64']);
      for (final args in images) {
        expect(args, containsAll(['--load', 'FACTORY_BUILD_SHA=$revisionA']));
        expect(args, isNot(contains('--push')));
      }
      for (final args in calls.where(
        (args) => args.first == 'docker' && args[1] == 'run',
      )) {
        expect(
          args,
          containsAll([
            '--read-only',
            '--cap-drop',
            'ALL',
            'no-new-privileges:true',
          ]),
        );
        expect(args, isNot(contains('-p')));
      }
      expect(
        calls.where((args) => args.contains('scripts.web_smoke')),
        hasLength(2),
      );
      expect(calls.where((args) => args.contains('rm')), hasLength(4));
      final dest = File('${temp.path}/evidence/web.json');
      await writeWebAcceptance(dest, report);
      final raw = dest.readAsStringSync();
      expect(jsonDecode(raw), report);
      await expectLater(
        writeWebAcceptance(dest, {...report, 'clean': false}),
        throwsA(anything),
      );
      expect(dest.readAsStringSync(), raw);
      final invalid = File('${temp.path}/bad.json');
      await expectLater(
        writeWebAcceptance(invalid, {...report, 'accepted': true}),
        throwsA(anything),
      );
      expect(invalid.existsSync(), false);
    },
  );
  test('missing daemon and explicitly skipped browsers cannot pass', () async {
    runner.tools['docker'] = null;
    final report = await runner.run(skipBrowsers: true);
    expect(report['checks']['arm64']['status'], 'missing');
    expect(report['checks']['amd64']['status'], 'missing');
    expect(report['checks']['firefox']['status'], 'skipped');
    expect(runner.steps, ['http']);
    expect(calls.any((args) => args.first == 'docker'), false);
    expect(acceptanceSummary(report, revisionA)['result'], 'incomplete');
  });
  test(
    'failed build blocks HTTP and browsers, Docker remains independent',
    () async {
      runner = Runner(temp, (args, cwd, seconds) async {
        calls.add(args);
        if (args.first != 'docker') throw TimeoutException('expired');
        return '';
      });
      final report = await runner.run();
      expect(runner.steps, isEmpty);
      expect(report['checks']['build']['reason'], 'Time limit exceeded');
      expect(report['checks']['http']['status'], 'skipped');
      expect(report['checks']['webkit']['status'], 'skipped');
      expect(report['checks']['amd64']['status'], 'passed');
      expect(acceptanceSummary(report, revisionA)['result'], 'failed');
    },
  );
  test(
    'failed container still cleans up its unique image and container',
    () async {
      runner = Runner(temp, (args, cwd, seconds) async {
        calls.add(args);
        if (args[1] == 'exec') throw TimeoutException('expired');
        return '';
      });
      final report = await runner.run();
      expect(report['checks']['amd64']['status'], 'failed');
      expect(report['checks']['arm64']['status'], 'failed');
      final names = calls
          .where((args) => args.contains('rm'))
          .map((args) => args.last);
      expect(names, hasLength(4));
      expect(names.toSet(), hasLength(2));
      expect(
        names,
        everyElement(matches(RegExp(r'^factory-acceptance-[a-f0-9]{32}$'))),
      );
    },
  );
  test('clean start cannot mask an edit or a moved commit', () async {
    for (final end in [
      (sha: revisionB, clean: true),
      (sha: revisionA, clean: false),
      (sha: null, clean: false),
    ]) {
      runner.visits = 0;
      runner.finish = end;
      final report = await runner.run();
      expect(report['commit'], revisionA);
      expect(report['clean'], false);
      expect(acceptanceSummary(report, revisionA)['result'], 'incomplete');
    }
  });

  test('reference checks cannot pass without the selected backend', () async {
    final comparison = Runner(
      temp,
      (args, cwd, timeout) async => '',
      reference: true,
    );
    comparison.tools['python'] = null;
    final result = await comparison.run(skipDocker: true);
    expect(comparison.steps, isEmpty);
    for (final name in ['http', 'chromium', 'firefox', 'webkit']) {
      expect(result['checks'][name]['status'], 'missing');
      expect(result['checks'][name]['reason'], contains('python'));
    }
    expect(acceptanceSummary(result, revisionA)['accepted'], false);
  });
}
