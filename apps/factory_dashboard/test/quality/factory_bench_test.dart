import '../support.dart';

import 'dart:convert';

import 'package:factory_dashboard/quality/bench_series.dart';
import 'package:factory_dashboard/quality/factory_bench.dart';

BenchRow sample(
  String series,
  int i, {
  String status = 'passed',
  String branch = 'main',
}) => {
  'id': '$series-$i',
  'attempt': i,
  'count': 3,
  'trigger': 'bench',
  'mode': 'test',
  'series': series,
  'started': '2026-12-19T10:01:0${i}Z',
  'branch': branch,
  'directory': '/private/path',
  'output': 'secret',
  'status': status,
  'seconds': 2.5,
  'commit': 'a' * 40,
};
void main() {
  testDashboard('Cancel only our active run and stop the series', (t) async {
    final actions = <String>[];
    await t.show(
      TestApp(
        home: FactoryBench(
          projects: const [
            {'key': 'a', 'repository': 'owner/a', 'directory': '/work/a'},
          ],
          request: (route, body) async {
            final data = jsonDecode(body);
            final action = data['action'];
            actions.add(action);
            if (action == 'cancel') {
              expect(data['id'], 'our-id');
              return '{"history":[]}';
            }
            return jsonEncode({
              'history': [],
              if (actions.length > 1) 'active': {'id': 'our-id'},
              if (action == 'start') 'launched': 'our-id',
            });
          },
        ),
      ),
    );
    await t.pump();
    await t.tap(see.text('Starting the series'));
    await t.pump();
    await t.tap(see.text('Stop · 1/3'));
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(actions, ['status', 'start', 'status', 'cancel']);
  });
  test('Only comparable full series determine regression, export omits logs and paths', () {
    final data = seriesFor(
      'demo',
      [
        sample('partial', 1, status: 'cancelled'),
        sample('new', 3, status: 'failed'),
        sample('new', 2),
        sample('new', 1),
        for (int i = 3; i > 0; i--)
          sample('branch', i, status: 'failed', branch: '=cmd,"x"'),
        for (int i = 3; i > 0; i--) sample('base', i),
        {...sample('ignore', 1), 'trigger': 'manual'},
      ],
      'test',
      3,
    );
    expect(data.length, 4);
    expect(data.first.score, isNull);
    expect(data[1].regression, isTrue);
    expect(data[1].baseline!.score, 100);
    expect(data[2].baseline, isNull);
    final json = benchExport(data, 'json');
    expect(json, isNot(contains('secret')));
    expect(json, isNot(contains('/private')));
    expect(jsonDecode(json)[1]['runs'].first['attempt'], 1);
    expect(benchExport(data, 'csv'), contains("'=cmd,\"\"x\"\""));
  });

  for (final width in [360.0, 1100.0]) {
    testDashboard('Run and compare at $width', (t) async {
      await t.resize(width, 850);
      final rows = <BenchRow>[];
      await t.show(
        TestApp(
          home: FactoryBench(
            projects: [
              for (final k in ['a', 'b'])
                {'key': k, 'repository': 'owner/$k', 'directory': '/work/$k'},
            ],
            request: (route, body) async {
              final p = jsonDecode(body);
              expect(route, 'checks');
              if (p['action'] == 'start') {
                expect(p['key'], 'a');
                expect(p['bench']['previous'], rows.firstOrNull?['id']);
                rows.insert(0, sample('series', rows.length + 1));
                return jsonEncode({
                  'history': rows,
                  'launched': rows.first['id'],
                });
              }
              return jsonEncode({
                'history': p['key'] == 'a'
                    ? rows
                    : [
                        for (int i = 3; i > 0; i--)
                          sample('other', i, status: 'failed'),
                      ],
              });
            },
          ),
        ),
      );
      await t.pump();
      await t.tap(see.text('Starting the series'));
      await t.pump();
      expect(see.text('100.0 %'), findsOneComponent);
      await t.choose(see.text('Without comparison'), 'owner/b');
      await t.pump();
      expect(see.text('0.0 %'), findsOneComponent);
      expect(rows.length, 3);
    });
  }
}
