import 'dart:convert';
import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  late Directory folder;
  final fixture = jsonDecode(
    File('../../docs/contracts/analytics.json').readAsStringSync(),
  );
  final now = DateTime.parse(fixture['now']);
  setUp(() {
    folder = Directory.systemTemp.createTempSync('analytics');
    Directory('${folder.path}/usage').createSync();
    addTearDown(() => folder.delete(recursive: true));
  });
  void add(int i, Map input, [Map? usage]) {
    File('${folder.path}/$i.json').writeAsStringSync(jsonEncode(input));
    if (usage != null)
      File('${folder.path}/usage/$i.json').writeAsStringSync(jsonEncode(usage));
  }

  void populate() {
    var i = 0;
    for (final pair in fixture['inputs']) add(i++, pair.first, pair.last);
  }

  Map<String, dynamic> view({
    String unit = 'day',
    String? project,
    Set<String>? allowed,
  }) => analyzeRuns(
    folder,
    catalog: {'softwarefactory', 'demobutton'},
    workers: {'qa'},
    unit: unit,
    now: now,
    project: project,
    allowed: allowed,
  );
  test(
    'Python report and CRLF export match including nulls, zero costs and weighted utilization',
    () {
      populate();
      final report = view();
      expect(report, fixture['report']);
      final csv = analyticsCsv(report);
      expect(csv, fixture['csv']);
      expect(csv, isNot(contains('private')));
    },
  );
  test('validate legacy CSV and all filtered engine responses', () {
    populate();
    expect(
      decodeAnalyticsPayload(
        jsonEncode(fixture),
        unit: 'day',
        project: null,
      )['csv'],
      fixture['csv'],
    );
    for (final unit in periods) {
      for (final project in [null, 'softwarefactory', 'demobutton']) {
        final report = view(unit: unit, project: project);
        final body = jsonEncode({
          'report': report,
          'csv': analyticsCsv(report),
        });
        expect(
          decodeAnalyticsPayload(body, unit: unit, project: project)['report'],
          report,
        );
      }
    }
  });

  test('reject mixed analytics exports, foreign groups and invalid counts', () {
    populate();
    final report = view();
    String body(Map<String, dynamic> value) =>
        jsonEncode({'report': value, 'csv': analyticsCsv(value)});
    void reject(String data, {String? project}) => expect(
      () => decodeAnalyticsPayload(data, unit: 'day', project: project),
      throwsFormatException,
    );
    reject(jsonEncode({'report': report, 'csv': 'another export'}));
    reject(body({...report, 'unit': 'week'}));
    reject(body({...report, 'project': 'demobutton'}), project: 'demobutton');
    reject(body({...report, 'timeline': <String, dynamic>{}}));
    reject(body({...report, 'workers': <String, dynamic>{}}));
    reject(
      body({
        ...report,
        'total': <String, dynamic>{...report['total'], 'passed': -1},
      }),
    );
    reject('{"report":null,"report":{}}');
    reject('{"error":"login"}');
  });

  test('round weighted utilization and history coverage consistently', () {
    final first = fixture['inputs'].first;
    add(
      1,
      {
        ...first[0],
        'coverage': {'total': 32, 'covered': 1, 'minimum': 0},
      },
      {...first[1], 'busySeconds': 1, 'capacitySeconds': 32},
    );
    expect(recentRuns(folder).single['coverage']['percent'], 3.12);
    expect(view()['total']['utilization'], 3.12);
  });
  test('duration totals and means use millisecond ties to even', () {
    final first = fixture['inputs'].first;
    for (final (id, seconds) in [(1, 0.0625), (2, 0.063)]) {
      add(id, {
        ...first[0],
        'steps': [
          {'status': 'passed', 'seconds': seconds},
        ],
      });
    }
    expect(recentRuns(folder).map((r) => r['seconds']), [0.063, 0.062]);
    expect(view()['total']['averageSeconds'], 0.062);
    expect(reportSeconds(0.1875), 0.188);
    for (final (part, total) in [(-1, 1), (2, 1), (0, 0)]) {
      expect(() => reportPercentage(part, total), throwsArgumentError);
    }
  });

  test('UTC offsets, future records and calendar boundaries', () {
    populate();
    expect(view()['timeline']['2025-12-31']['passed'], 1);
    expect(view(unit: 'week')['timeline']['2025-12-29']['runs'], 2);
    expect(view(unit: 'month')['timeline']['2025-12-01']['runs'], 3);
    expect(view(unit: 'month')['total']['runs'], 4);
    expect(() => view(unit: 'quarter'), throwsFormatException);
    expect(() => view(project: 'unknown'), throwsFormatException);
  });
  test('filters operate on all reports and respect project scope', () {
    populate();
    for (var i = 10; i < 111; i++) add(i, fixture['inputs'][0][0]);
    expect(view()['total']['runs'], 104);
    expect(view(project: 'demobutton')['total']['blocked'], 1);
    expect(view(allowed: {'demobutton'})['total']['runs'], 1);
    expect(view(allowed: {})['projects'], isEmpty);
  });
  test('partial durations and untrusted usage are excluded', () {
    final record = fixture['inputs'].first;
    var i = 0;
    for (final patch in [
      {'project': 'wrong'},
      {'source': ''},
      {'head': 'b' * 40},
      {'costMicros': false},
      {'costMicros': -1},
    ]) {
      add(
        ++i,
        {
          ...record[0],
          'steps': [
            {'status': 'failed'},
          ],
        },
        {...record[1], ...patch},
      );
    }
    final total = view()['total'];
    expect(total['EUR'], isNull);
    expect(total['averageSeconds'], isNull);
    expect(total['runs'], 5);
  });
}
