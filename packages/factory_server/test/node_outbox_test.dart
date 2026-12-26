import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  test('resume the Python pending table after a lost reply and a mismatched acknowledgement', () async {
    final folder = Directory.systemTemp.createTempSync('legacy node ');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/pending.sqlite3');
    // Raw SQLite rows produced by scripts.recovery.Outbox on fdb22f4.
    const committed =
        '287a0e206d7efc3d8b47a3b17120d9b851b944d695a7a4633b14c84b6117ebd7';
    const missing =
        '5c55c04c9426e9d90fda1061206dc10503e030d27de69fb81f1c0f0f0a813ce5';
    final db = sqlite3.open(file.path);
    try {
      db.execute('CREATE TABLE pending(id TEXT PRIMARY KEY,body TEXT)');
      db.execute('INSERT INTO pending VALUES(?,?),(?,?)', [
        committed,
        r'{"op": "progress", "step": "commit", "value": {"code": 0, "status": "passed"}}',
        missing,
        r'{"op": "stopped", "reason": "Ger\u00e4t wurde gepr\u00fcft."}',
      ]);
    } finally {
      db.close();
    }
    var sends = 0;
    Future<RowData> reconcile(RowData row) async {
      if (row['op'] == 'sync')
        return {
          'received': [committed],
          'cancel': false,
        };
      expect(row, {
        'op': 'stopped',
        'reason': 'Gerät wurde geprüft.',
        'event': missing,
      });
      sends++;
      return {'event': sends == 1 ? committed : missing, 'cancel': true};
    }

    await expectLater(NodeOutbox(file).flush(reconcile), throwsFormatException);
    expect(await NodeOutbox(file).flush(reconcile), true);
    expect(await NodeOutbox(file).flush(reconcile), false);
    expect(sends, 2);
  });
}
