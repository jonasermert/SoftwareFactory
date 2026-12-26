import 'dart:convert';
import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  // Port tests/test_history.py using real files for ordering and isolation.
  const row = <String, dynamic>{
    'project': 'demo',
    'status': 'failed',
    'recordedAt': '2026-12-01T12:00:00Z',
  };

  Directory fixture() {
    final dir = Directory.systemTemp.createTempSync('run history ');
    addTearDown(() => dir.delete(recursive: true));
    return dir;
  }

  test(
    'limit public runs after UTC ordering, retain the complete operator view',
    () {
      final dir = fixture();
      for (var i = 0; i < 105; i++) {
        File('${dir.path}/z$i.json').writeAsStringSync(jsonEncode(row));
      }
      File('${dir.path}/a.json').writeAsStringSync(
        jsonEncode({
          ...row,
          'recordedAt': '2026-12-01T14:01:00+02:00',
          'head': 'a' * 40,
        }),
      );
      final public = recentRuns(dir);
      expect(public, hasLength(100));
      expect(public.first['head'], 'a' * 12);
      expect(public.first['recordedAt'], '2026-12-01 12:01:00 UTC');
      expect(public.map((r) => r['runId']).toSet(), hasLength(100));
      final runs = readRuns(dir);
      expect(runs, hasLength(106));
      expect(runs.first.row['head'], 'a' * 40);
      expect(readRuns(dir, seen: {runs.first.path}), hasLength(105));
    },
  );

  test('ignore corrupt records instead of promoting them to latest run', () {
    final dir = fixture();
    final entries = [
      row,
      {
        ...row,
        'project': 'second',
        'status': 'passed',
        'recordedAt': '2024-02-29T23:15:01.12-02:30',
      },
      for (final stamp in [
        'invalid',
        '2027-02-29T12:00:00Z',
        '2026-12-32T00:00:00Z',
        '2027-01-01T24:00:00Z',
        '2027-01-01T12:60:00+01:00',
        '2027-01-01T12:00:60Z',
        '2027-01-01T12:00:00+24:00',
        '2027-01-01T12:00:00',
      ])
        {...row, 'recordedAt': stamp},
      {...row, 'head': null},
      {...row, 'steps': null},
      {
        ...row,
        'steps': [null],
      },
      {
        ...row,
        'steps': [
          {'status': 'failed', 'argv': null},
        ],
      },
    ];
    for (final (i, entry) in entries.indexed) {
      File('${dir.path}/$i.json').writeAsStringSync(jsonEncode(entry));
    }
    final runs = readRuns(dir);
    expect(runs.map((r) => r.row['project']), ['demo', 'second']);
    expect(runs.last.row['recordedAt'], '2024-03-01T01:45:01.120000+00:00');
    expect(recentRuns(dir), hasLength(2));
  });

  test('publish only valid measurements and allowlisted command fields', () {
    final dir = fixture();
    File('${dir.path}/a.json').writeAsStringSync(
      jsonEncode({
        ...row,
        'steps': [
          {
            'status': 'failed',
            'seconds': 1.5,
            'exit_code': 1,
            'argv': ['flutter', 'test', 'SECRET'],
          },
        ],
        'advice': 'SECRET',
        'diagnosis': 'test',
        'coverage': {'covered': 2, 'total': 3, 'minimum': 80},
      }),
    );
    final result = recentRuns(dir).single;
    expect(result['coverage']['percent'], 66.67);
    expect(result['seconds'], 1.5);
    expect(result['steps'].single['exitCode'], 1);
    expect(result['steps'].single['name'], 'flutter test');
    expect(jsonEncode(result), isNot(contains('SECRET')));
    expect(result.containsKey('file'), isFalse);
    final invalid =
        summarizeRun({
          ...row,
          'steps': [
            {'status': 'blocked', 'seconds': double.nan},
          ],
          'coverage': {'covered': 9, 'total': 5, 'minimum': 100},
        }, 'sample').row;
    expect(invalid.containsKey('seconds'), isFalse);
    expect(invalid.containsKey('coverage'), isFalse);
  });

  test(
    'local runs remain in operator history only and raw parameters are private',
    () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final row = {
        'project': 'demo',
        'recordedAt': '2026-12-01T10:00:00+02:00',
        'head': 'a' * 40,
        'status': 'passed',
        'steps': [
          {
            'argv': ['dart', 'test', 'private'],
            'seconds': 1.2,
            'exit_code': 0,
            'status': 'passed',
          },
        ],
      };
      File('${dir.path}/1.json').writeAsStringSync(jsonEncode(row));
      File('${dir.path}/2.json').writeAsStringSync(
        jsonEncode({...row, 'project': 'local_package', 'local': true}),
      );
      File('${dir.path}/bad.json').writeAsStringSync('invalid');
      expect(readRuns(dir), hasLength(2));
      final public = recentRuns(dir).single;
      expect(public['head'], 'a' * 12);
      expect(public['recordedAt'], '2026-12-01 08:00:00 UTC');
      expect(jsonEncode(public), isNot(contains('private')));
      expect(jsonEncode(public), isNot(contains(dir.path)));
      expect(public['steps'].single['name'], 'dart test');
      expect(public['seconds'], 1.2);
    },
  );
}
