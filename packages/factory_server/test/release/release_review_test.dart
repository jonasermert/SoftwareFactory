import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

final head = 'a' * 40;
final now = DateTime.utc(2026, 12, 20);
const cost = {
  'sample': 'same-task',
  'workMinutes': 10,
  'waitMinutes': 2,
  'reworkMinutes': 1,
};

Map<String, dynamic> candidate() => {
  'schema': 'factory.candidate.v1',
  'commit': head,
  'required': ['web'],
  'owner': 'operator',
  'reviewer': 'independent',
  'decision': 'release',
  'rationale': 'private note',
  'installationGuide': 'install',
  'operationsGuide': 'ops',
  'reviewReference': 'check-9',
  'phase500': cost,
  'current': {...cost, 'reworkMinutes': 5},
  'platforms': {
    'web': <String, dynamic>{
      'commit': head,
      'mode': 'real',
      'passed': true,
      'reference': 'run',
      'limits': 'test dataset',
      'rollback': 'previous',
      'rollbackTested': true,
      'risks': [],
      'checkedAt': '2026-12-19T00:00:00Z',
      'validUntil': '2026-12-21T00:00:00Z',
    },
  },
};

// Port of tests/test_release_review.py. No decision or credentials from the
// operator profile may enter these checks.
void main() {
  late Map<String, dynamic> data;
  setUp(() => data = candidate());
  Map audit() => auditCandidate(data, head, now);
  test('complete evidence reports the delta but grants no release', () {
    expect(audit(), {
      'schema': 'factory.release-review.v1',
      'commit': head,
      'decision': 'release',
      'checkedAt': '2026-12-20T00:00:00+00:00',
      'globalBlockers': [],
      'platforms': [
        {'platform': 'web', 'blockers': []},
      ],
      'differenceFrom500': {
        'workMinutes': 0,
        'waitMinutes': 0,
        'reworkMinutes': 4,
        'totalMinutes': 4,
      },
      'evidenceComplete': true,
      'inconsistent': false,
      'release': null,
    });
    for (final choice in ['stop', 'rework']) {
      data['decision'] = choice;
      final report = audit();
      expect(report['decision'], choice);
      expect(report['release'], isNull);
      expect(jsonEncode(report), isNot(contains('private note')));
    }
  });
  test('reviewer identity and incomparable cost samples block approval', () {
    data['reviewer'] = ' OPERATOR ';
    for (final invalid in [
      <String, dynamic>{},
      {...cost, 'workMinutes': true},
      {...cost, 'sample': 'other'},
      {...cost, 'waitMinutes': -1},
    ]) {
      data['current'] = invalid;
      final result = audit();
      expect(result['globalBlockers'], [
        'independent-review',
        'cost-comparison',
      ]);
      expect(result['differenceFrom500'], isNull);
      expect(result['inconsistent'], true);
    }
  });
  test('missing Windows evidence and all web blockers remain separate', () {
    data['required'].add('windows');
    data['platforms']['web'].addAll(<String, dynamic>{
      'mode': 'simulation',
      'commit': 'b' * 40,
      'rollbackTested': false,
      'risks': [
        {'reference': 'ticket', 'state': 'open'},
      ],
      'validUntil': now.toIso8601String(),
    });
    final result = audit();
    expect(result['inconsistent'], true);
    expect(result['platforms'], [
      {
        'platform': 'web',
        'blockers': [
          'commit',
          'test',
          'rollback',
          'expired-or-future',
          'risk-1-owner-or-reference',
          'risk-1-unresolved',
        ],
      },
      {
        'platform': 'windows',
        'blockers': ['platform-missing'],
      },
    ]);
  });
  test('different revision and duplicate targets are invalid', () {
    expect(() => auditCandidate(data, 'b' * 40, now), throwsFormatException);
    data['required'].add('web');
    expect(audit, throwsFormatException);
  });

  final binary = Platform.environment['FACTORY_DART_BINARY'];
  test(
    'compiled review returns distinct exit codes without leaking input',
    () async {
      final folder = await Directory.systemTemp.createTemp('candidate review ');
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/candidate.json');
      data['platforms']['web']['validUntil'] = '2099-01-01T00:00:00Z';
      data['platforms']['web']['checkedAt'] = '2020-01-01T00:00:00Z';
      Future<void> check(String input, int code) async {
        await file.writeAsString(input);
        final result = await Process.run(
          binary!,
          ['release-review', file.path, '--commit', head],
          workingDirectory: folder.path,
          includeParentEnvironment: false,
        );
        expect(result.exitCode, code);
        for (final log in [result.stdout, result.stderr]) {
          expect(log, isNot(contains('private note')));
        }
        if (code == 2) {
          expect(result.stdout, isEmpty);
          expect(result.stderr, isNotEmpty);
        } else {
          final report = jsonDecode(result.stdout);
          final instant = DateTime.parse(report['checkedAt']);
          expect(report, auditCandidate(data, head, instant));
        }
      }

      await check(jsonEncode(data), 0);
      data['decision'] = 'stop';
      await check(jsonEncode(data), 1);
      data['decision'] = 'release';
      data['required'].add('windows');
      await check(jsonEncode(data), 1);
      final raw = jsonEncode(data);
      await check('{"decision":"stop",${raw.substring(1)}', 2);
      await check('$raw${' ' * 1048576}', 2);
    },
    skip: binary == null ? 'Requires FACTORY_DART_BINARY' : false,
  );
}
