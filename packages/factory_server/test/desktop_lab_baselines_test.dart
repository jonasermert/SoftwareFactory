import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart' show orderJson;
import 'package:factory_reports/lab.dart' show labTools;
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const key = 'softwarefactory';
  const password = 'temporary desktop profile';
  late Directory state;
  late Dashboard app;
  late DesktopSession session;
  Future<RowData> send(String path, RowData body, {int status = 200}) async {
    final result = await session.dispatch(
      jsonEncode({'path': path, 'body': jsonEncode(body)}),
    );
    expect(
      result['status'],
      status,
      reason: '$path ${body['op']} ${body['ref']}',
    );
    return result['body'];
  }

  Future<void> open({bool first = false}) async {
    app = await Dashboard.open(
      Directory('../..'),
      state,
      desktopMode: true,
      dartFactory: true,
    );
    session = DesktopSession(app);
    await send(first ? 'setup' : 'login', {
      'name': 'admin',
      'password': password,
    });
  }

  setUp(() async {
    state = Directory.systemTemp.createTempSync('desktop examples ');
    addTearDown(() => state.delete(recursive: true));
    await open(first: true);
    addTearDown(() => app.close());
  });
  int block(int phase) => phase - (phase - 1) % 10;
  Future<List> cards(
    int phase,
    String op,
    RowData fields, {
    int status = 200,
  }) async {
    final result = await send('overview', {
      'action': 'operations',
      'page': 'lab${block(phase)}',
      'op': op,
      'project': key,
      'ref': op.isEmpty ? '' : '$phase',
      'fields': fields,
    }, status: status);
    return status == 200 ? result['cards'] : [];
  }

  for (final start in [301, 401]) {
    test(
      'desktop lab $start through ${start + 99} replays pinned results',
      () async {
        final rows = File('../../tests/baseline_$start.jsonl')
            .readAsLinesSync();
        expect(rows, hasLength(100));
        for (final (index, line) in rows.indexed) {
          final phase = start + index;
          final expected = jsonDecode(line);
          final reason = 'phase $phase · ${expected['criterion']}';
          expect(expected['phase'], phase, reason: reason);
          final raw = labTools[phase]!.example;
          final input = start == 301 ? orderJson(jsonDecode(raw)) : raw;
          final preview = (await cards(phase, 'evaluate', {
            'Enter JSON': input,
          })).singleWhere((card) => card['title'] == 'Preview');
          final data = jsonDecode(preview['export']);
          final fixed = preview['actions'].single['fixed'] as RowData;
          expect(data['example'], isFalse, reason: reason);
          expect(fixed['Enter JSON'], input, reason: reason);
          for (final name in ['phase', 'issue', 'result']) {
            expect(data[name], expected[name], reason: reason);
          }
          if (start == 301) {
            await cards(phase, 'evaluate', {'Enter JSON': '[]'}, status: 400);
            continue;
          }
          final other = block(phase) + (phase - block(phase) + 1) % 10;
          await cards(other, 'save', fixed, status: 400);
          await cards(phase, 'save', fixed);
          if (phase % 10 == 0) {
            await app.close();
            await open();
          }
          final history = (await cards(
            phase,
            '',
            {},
          )).singleWhere((card) => card['title'] == 'Saved results · $phase');
          final saved = jsonDecode(history['export']).single;
          expect(saved['project'], key, reason: reason);
          expect(saved['token'], fixed['token'], reason: reason);
          for (final name in ['phase', 'issue', 'result']) {
            expect(saved[name], expected[name], reason: reason);
          }
        }
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }
}
