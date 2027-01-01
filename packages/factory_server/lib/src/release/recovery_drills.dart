part of '../../factory_server.dart';

const recoveryFaults = [
  'API offline',
  'Transfer unterbrochen',
  'Storage full',
  'Test machine stopped',
];

Future<RowData> recoveryDrill(String fault) async {
  _allowed(recoveryFaults.contains(fault));
  final folder = await Directory.systemTemp.createTemp('factory-recovery-');
  try {
    final out = NodeOutbox(File(p.join(folder.path, 'pending.sqlite3')));
    out.add({'op': 'progress', 'step': 'tree'});
    final events = ['Secured card'], received = <String>{};
    Future<RowData> send(RowData message) async {
      if (message['op'] == 'sync')
        return {'received': received.toList(), 'cancel': false};
      received.add(message['event']);
      return {'event': message['event'], 'cancel': false};
    }

    final store = await BoardStore._open(folder, true);
    final records = _Records(store, 'probe');
    final job = {
      'id': 'probe',
      'task': 1,
      'version': 1,
      'results': <String, dynamic>{},
      'created': _epoch(),
      'state': 'waiting',
    };
    try {
      await store.customStatement(
        "INSERT INTO tasks(project,title) VALUES('probe','Test')",
      );
      await records.save('run', 'probe', job);
      if (fault == recoveryFaults[0] || fault == recoveryFaults[1]) {
        try {
          await out.flush((message) async {
            if (fault == recoveryFaults[0])
              throw const SocketException('ConnectionError');
            final reply = await send(message);
            if (message['op'] != 'sync')
              throw const SocketException('EOFError');
            return reply;
          });
        } on SocketException catch (error) {
          events.add(error.message);
        }
      } else if (fault == recoveryFaults[2]) {
        final limited = sql.sqlite3.open(store.file.path);
        try {
          final pages =
              limited.select('PRAGMA page_count').single.values.single as int;
          limited.execute('PRAGMA max_page_count=$pages');
          limited.execute('UPDATE tasks SET title=zeroblob(1048576)');
        } on sql.SqliteException catch (error) {
          if (error.resultCode != 13) rethrow;
          events.add(error.message);
        } finally {
          limited.close();
        }
      } else {
        await records.save('run', 'probe', {
          ...job,
          'state': 'running',
          'started': _epoch(),
        });
        events.add('InterruptedError');
      }
    } finally {
      await store.close();
    }
    final watch = Stopwatch()..start();
    await out.flush(send);
    await out.flush(send);
    final trial = await BoardStore._open(folder, true);
    try {
      final r = _Records(trial, 'probe');
      final saved = (await r.get('run', 'probe'))!['state'];
      await _recoverBoard(trial);
      final rows = (await r.all('run')).map((j) => j['state']).toList();
      final cards = await trial.rows('SELECT title FROM tasks');
      final votes = await trial.rows('SELECT task FROM order_decisions');
      final expected = fault == recoveryFaults[3] ? 'interrupted' : 'waiting';
      final ok =
          rows.singleOrNull == expected &&
          cards.singleOrNull?['title'] == 'Test' &&
          votes.isEmpty &&
          received.length == 1 &&
          events.length == 2;
      events.add('Reopened');
      return {
        'fault': fault,
        'events': events,
        'expected': expected,
        'saved': saved,
        'actual': rows,
        'cards': cards.length,
        'decisions': votes.length,
        'receipts': received.length,
        'recoveryMs': watch.elapsedMicroseconds / 1000,
        'ok': ok,
        'next': ok ? 'None' : 'Checking the data',
      };
    } finally {
      await trial.close();
    }
  } finally {
    await folder.delete(recursive: true);
  }
}

extension _DisruptionSamples on _OperationsPage {
  Future<List<RowData>> drills() async {
    if (op == 'test') {
      await keepVersion('rehearsal', {
        'time': now,
        'results': [
          for (final fault in recoveryFaults) await recoveryDrill(fault),
        ],
      });
    }
    return [
      _report(
        'Isolated SQLite test profile',
        recoveryFaults,
        recoveryFaults,
        actions: [if (operator) _choice('Starting samples', 'test')],
      ),
      for (final item in (await all('rehearsal')).take(3))
        _report("${item['time']}", item, [
          for (final r in item['results'])
            "${r['fault']} · ${r['saved']} → ${r['expected']} · ${r['recoveryMs'].toStringAsFixed(2)} ms · ${r['next']}",
        ]),
    ];
  }
}
