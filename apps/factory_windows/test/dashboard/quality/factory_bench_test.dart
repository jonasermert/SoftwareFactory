import 'dart:convert';
import 'dart:io';

import 'package:factory_dashboard/quality/bench_series.dart';
import 'package:factory_windows/dashboard/quality/bench_save.dart';
import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:factory_windows/dashboard/quality/factory_bench.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets('Cancel only our active run and stop the series', (t) async {
    final actions = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FactoryBench(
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
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Starting the series'));
    await t.pump();
    await t.tap(find.text('Stop · 1/3'));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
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
  test('Desktop exports to chosen folder and respects cancellation', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    expect(await saveBench('csv', 'test', () async => null), isNull);
    await saveBench('csv', 'test', () async => dir.path);
    expect((dir.listSync().single as File).readAsStringSync(), 'test');
  });
  for (final width in [360.0, 1100.0]) {
    testWidgets('Run and compare at $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 850));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final rows = <BenchRow>[];
      await t.pumpWidget(
        MaterialApp(
          theme: factoryTheme(),
          home: Scaffold(
            body: FactoryBench(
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
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Starting the series'));
      await t.pumpAndSettle();
      expect(find.text('100.0 %'), findsOneWidget);
      await t.tap(find.text('Without comparison'));
      await t.pumpAndSettle();
      await t.tap(find.text('owner/b').last);
      await t.pumpAndSettle();
      expect(find.text('0.0 %'), findsOneWidget);
      expect(rows.length, 3);
      expect(t.takeException(), isNull);
    });
  }
}
