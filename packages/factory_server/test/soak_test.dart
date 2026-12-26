import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory temp;
  late File log;
  setUp(() {
    temp = Directory(
      Directory.systemTemp
          .createTempSync('endurance-')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => temp.deleteSync(recursive: true));
    log = File(p.join(temp.path, 'run.jsonl'));
  });
  test('real loopback disconnects after durable receipt and fresh outbox syncs without duplicate deliveries', () async {
    final lines = <String>[];
    final db = File(p.join(temp.path, 'outbox.sqlite3'));
    await exerciseNodeOutbox(db, 7, (row) => lines.add(jsonEncode(row)));
    expect(lines.length, 7);
    expect(
      lines.map((line) => jsonDecode(line)['consistent']),
      everyElement(true),
    );
    final summary = await summarizeSoak(
      Stream.fromIterable(lines),
      4 * 1024 * 1024 * 1024,
      10000,
    );
    expect(summary['passed'], true);
    expect(summary['errors'], {'ack_lost': 3});
    expect(summary['maxDartRssBytes'], greaterThan(0));
    expect(
      (await summarizeSoak(
        Stream.fromIterable(lines.skip(1)),
        4 * 1024 * 1024 * 1024,
        10000,
      ))['passed'],
      false,
    );
    expect(
      (await summarizeSoak(Stream.fromIterable(lines), 1, 10000))['passed'],
      false,
    );
    await expectLater(
      exerciseNodeOutbox(db, 1, (_) {}),
      throwsA(isA<Denied>()),
    );
  });
  test('legacy measurements, out-of-order and unexpected failures, latency and allocation limits', () async {
    final row = {
      'index': 0,
      'pythonBytes': 128,
      'elapsedMs': 22,
      'consistent': true,
      'fault': 'ack_lost',
    };
    log.writeAsStringSync('${jsonEncode(row)}\n');
    expect(await runnerSoak(log, read: true, ms: 22), {
      'cycles': 1,
      'maxPythonBytes': 128,
      'maxLatencyMs': 22,
      'passed': true,
      'errors': {'ack_lost': 1},
      'recovery': null,
    });
    expect((await runnerSoak(log, read: true, ms: 21))['passed'], false);
    final bad = {...row, 'index': 2, 'consistent': false, 'fault': 'dropped'};
    log.writeAsStringSync('${jsonEncode(bad)}\n', mode: FileMode.append);
    final result = await runnerSoak(log, read: true);
    expect(result['errors'], {
      'ack_lost': 1,
      'sequence': 1,
      'inconsistent': 1,
      'unexpected': 1,
    });
    expect(result['passed'], false);
    await expectLater(runnerSoak(log), throwsA(isA<FileSystemException>()));
    expect(log.readAsLinesSync(), hasLength(2));
    log.writeAsStringSync(jsonEncode({...row, 'pythonBytes': -1}));
    await expectLater(runnerSoak(log, read: true), throwsA(isA<Denied>()));
    for (final count in [0, 100001]) {
      await expectLater(
        runnerSoak(log, cycles: count, read: true),
        throwsA(isA<Denied>()),
      );
    }
  });
  test(
    'worker refuses paths and logs cannot silently mix allocation metrics',
    () async {
      await expectLater(soakWorker('../board'), throwsA(isA<Denied>()));
      final row = {
        'index': 0,
        'pythonBytes': 128,
        'elapsedMs': 22,
        'consistent': true,
        'fault': 'ack_lost',
      };
      await expectLater(
        summarizeSoak(
          Stream.fromIterable([
            jsonEncode(row),
            jsonEncode({
              ...row,
              'index': 1,
              'memoryMetric': 'dart.processRss',
              'dartRssBytes': 128,
            }),
          ]),
          256,
          100,
        ),
        throwsA(isA<Denied>()),
      );
    },
  );
}
