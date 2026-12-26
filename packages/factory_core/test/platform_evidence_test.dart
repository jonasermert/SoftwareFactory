import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:factory_core/platform_evidence.dart';
import 'package:test/test.dart';

void main() {
  PlatformEvidence sample(String target) => PlatformEvidence(
    target: target,
    mode: 'emulated',
    commit: 'a' * 40,
    version: '2.0.0-rc.11',
    runtime: '10.0.26100',
  );
  for (final target in platformSteps.keys) {
    test('complete $target measurement survives export and import', () async {
      final dir = await Directory.systemTemp.createTemp('measure-');
      addTearDown(() => dir.delete(recursive: true));
      final trial = sample(target);
      for (final key in platformSteps[target]!) {
        expect(
          await trial.measure(key, () async => 'secret test result'),
          'secret test result',
        );
      }
      final file = await trial.save(dir);
      final raw = await file.readAsString();
      expect(raw, isNot(contains('secret')));
      final data = jsonDecode(raw);
      validatePlatformEvidence(data);
      expect(data['checks'].keys, platformSteps[target]);
      expect(data['mode'], 'emulated');
      expect(
        data['checks'].values.map((row) => row['status']),
        everyElement('passed'),
      );
      data['authorization'] = 'private';
      expect(() => validatePlatformEvidence(data), throwsFormatException);
    });
  }
  test(
    'new platform evidence requires UTC timestamps with whole seconds',
    () async {
      final sampleRun = sample('pi-arm64');
      for (final key in platformSteps['pi-arm64']!) {
        await sampleRun.measure(key, () async {});
      }
      final row = sampleRun.report();
      for (final fraction in ['.001', '.000001', '.123456']) {
        final data = {...row, 'createdAt': '2025-01-01T00:00:00${fraction}Z'};
        expect(() => validatePlatformEvidence(data), throwsFormatException);
      }
    },
  );
  test('failure stops execution and omits exceptions', () async {
    final trial = sample('windows-amd64');
    await trial.measure('install', () async {});
    expect(trial.report, throwsFormatException);
    await expectLater(
      trial.measure('login', () async => throw StateError('sensitive')),
      throwsStateError,
    );
    await expectLater(trial.measure('flutter', () async {}), throwsStateError);
    expect(jsonEncode(trial.report()), isNot(contains('sensitive')));
    final checks = trial.report()['checks'];
    expect(checks['login']['status'], 'failed');
    expect(checks['rehearsal'], {'status': 'skipped', 'ms': 0});
  });
  test('measurements cannot overlap or reorder', () async {
    final trial = sample('pi-arm64');
    await expectLater(trial.measure('login', () async {}), throwsStateError);
    final end = Completer<void>();
    final first = trial.measure('container', () => end.future);
    expect(trial.report, throwsStateError);
    await expectLater(
      trial.measure('container', () async {}),
      throwsStateError,
    );
    end.complete();
    await first;
  });
}
