import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  test(
    'doctor probes the active SQLite and FTS provider without opening a board',
    () async {
      final empty = Directory.systemTemp.createTempSync('doctor-');
      addTearDown(() => empty.deleteSync(recursive: true));
      final report = await dartDoctor(empty);
      expect(report['sqlite3'], true);
      expect(report['fts5'], true);
      expect(report['workspace'], false);
      expect(report['passed'], false);
      expect(report.keys, isNot(contains('python3')));
      expect(empty.listSync(), isEmpty);
      final current = await dartDoctor(Directory('../..').absolute);
      expect(current['workspace'], true);
      expect(current['git'], true);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
