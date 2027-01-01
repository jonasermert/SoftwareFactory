part of '../../factory_server.dart';

/// A local queue for trusted runner coordinators. Project and capability
/// allowlists are supplied by the coordinator, never by the job.
class RunnerJournal {
  RunnerJournal(this.file);
  final File file;
  T _transaction<T>(T Function(sql.Database db) operation) =>
      _journal(file, (db) {
        db.execute('''
      CREATE TABLE IF NOT EXISTS jobs(
        id TEXT PRIMARY KEY, project TEXT NOT NULL, capability TEXT NOT NULL,
        generation INTEGER DEFAULT 0, owner TEXT, expires INTEGER, progress TEXT,
        complete INTEGER DEFAULT 0);
      CREATE TABLE IF NOT EXISTS dispatch(job TEXT, project TEXT, generation INTEGER, owner TEXT);
      CREATE TABLE IF NOT EXISTS rejected(job TEXT,generation INTEGER,digest TEXT);
      CREATE TABLE IF NOT EXISTS artifacts(job TEXT PRIMARY KEY, generation INTEGER, digest TEXT, data BLOB);
    ''');
        return operation(db);
      });

  void enqueue(String key, String project, String capability) {
    _allowed([key, project, capability].every(_journalId), 'invalid job');
    _transaction(
      (db) => db.execute(
        'INSERT INTO jobs(id,project,capability) VALUES(?,?,?)',
        [key, project, capability],
      ),
    );
  }

  int _expiration(int now, int ttl) {
    final expires = now + ttl;
    _allowed(ttl > 0 && expires > now, 'invalid lease');
    return expires;
  }

  RowData? claim(
    String worker,
    List<String> capabilities,
    List<String> projects,
    int now,
    int ttl,
  ) {
    _allowed(_journalId(worker), 'invalid lease');
    final expires = _expiration(now, ttl);
    return _transaction<RowData?>((db) {
      final jobs = db.select(
        '''SELECT j.* FROM jobs j WHERE complete=0 AND (owner IS NULL OR expires<=?)
        ORDER BY COALESCE((SELECT MAX(rowid) FROM dispatch d WHERE d.project=j.project),0),j.rowid''',
        [now],
      );
      for (final job in jobs) {
        if (!capabilities.contains(job['capability']) ||
            !projects.contains(job['project']))
          continue;
        final generation = (job['generation'] as int) + 1;
        _allowed(generation > 0, 'lease generation exhausted');
        db.execute(
          'UPDATE jobs SET owner=?,expires=?,generation=?,progress=NULL WHERE id=?',
          [worker, expires, generation, job['id']],
        );
        db.execute('INSERT INTO dispatch VALUES(?,?,?,?)', [
          job['id'],
          job['project'],
          generation,
          worker,
        ]);
        return {'job': job['id'], 'generation': generation, 'owner': worker};
      }
      return null;
    });
  }

  bool _current(sql.Database db, RowData ticket, int now) => db.select(
    'SELECT 1 FROM jobs WHERE id=? AND generation=? AND owner=? AND expires>? AND complete=0',
    [ticket['job'], ticket['generation'], ticket['owner'], now],
  ).isNotEmpty;

  bool heartbeat(RowData ticket, int now, int ttl, {String? progress}) {
    final expires = _expiration(now, ttl);
    return _transaction((db) {
      if (!_current(db, ticket, now)) return false;
      db.execute(
        'UPDATE jobs SET expires=?,progress=COALESCE(?,progress) WHERE id=?',
        [expires, progress, ticket['job']],
      );
      return true;
    });
  }

  String deliver(RowData ticket, int now, List<int> content, String expected) {
    final digest = sha256.convert(content).toString();
    _allowed(digest == expected, 'incomplete artifact');
    final String key = ticket['job'];
    final int generation = ticket['generation'];
    return _transaction((db) {
      final existing = db.select(
        '''SELECT a.digest FROM artifacts a JOIN jobs j ON a.job=j.id
          WHERE a.job=? AND a.generation=? AND j.owner=?''',
        [key, generation, ticket['owner']],
      );
      if (existing.isNotEmpty && existing.single['digest'] == digest)
        return 'duplicate';
      if (!_current(db, ticket, now)) {
        db.execute('INSERT INTO rejected VALUES(?,?,?)', [
          key,
          generation,
          digest,
        ]);
        return 'quarantined';
      }
      db.execute('INSERT INTO artifacts VALUES(?,?,?,?)', [
        key,
        generation,
        digest,
        content,
      ]);
      db.execute('UPDATE jobs SET complete=1 WHERE id=?', [key]);
      return 'accepted';
    });
  }

  List<RowData> reconcile(String owner, List<RowData> receipts, int now) {
    _allowed(_journalId(owner), 'runner');
    return _transaction((db) {
      final results = <RowData>[];
      for (final ticket in receipts) {
        final key = ticket['job'],
            generation = ticket['generation'],
            digest = ticket['digest'];
        _allowed(
          key is String &&
              generation is int &&
              generation > 0 &&
              digest is String &&
              RegExp(r'^[a-f0-9]{64}$').hasMatch(digest),
          'receipt',
        );
        final row = db
            .select(
              '''SELECT j.complete,j.expires,a.digest,a.data FROM jobs j
            LEFT JOIN artifacts a ON a.job=j.id AND a.generation=j.generation
            WHERE j.id=? AND j.owner=? AND j.generation=?''',
              [key, owner, generation],
            )
            .singleOrNull;
        var status = 'stale';
        if (row != null && row['complete'] == 1) {
          final data = row['data'];
          final valid =
              row['digest'] == digest &&
              data is List<int> &&
              sha256.convert(data).toString() == digest;
          status = valid ? 'acknowledged' : 'conflict';
        } else if (row != null && row['expires'] > now) {
          status = 'resend';
        }
        results.add({'job': key, 'generation': generation, 'status': status});
      }
      return results;
    });
  }
}

class WorkerCheckpoints {
  WorkerCheckpoints(this.file);
  final File file;
  RowData record(
    String job,
    int revision,
    String actor,
    String action, {
    RowData fields = const {},
  }) {
    _allowed(_journalId(job) && _journalId(actor) && revision >= 0, 'identity');
    return _journal(file, (db) {
      db.execute('''CREATE TABLE IF NOT EXISTS checkpoints(
          job TEXT, revision INTEGER, actor TEXT, action TEXT, payload TEXT,
          PRIMARY KEY(job,revision))''');
      final prior = db.select(
        'SELECT payload FROM checkpoints WHERE job=? ORDER BY revision DESC LIMIT 1',
        [job],
      ).singleOrNull;
      final RowData state = prior == null
          ? {
              'revision': 0,
              'owner': actor,
              'role': 'plan',
              'cursor': 0,
              'spent': 0,
              'reasons': [],
              'paused': false,
            }
          : decodeUniqueJson(prior['payload']);
      _allowed(
        state['revision'] == revision && state['owner'] == actor,
        'stale revision or different owner',
      );
      if (action == 'start' && prior == null) {
        final limit = fields['limit'];
        _allowed(limit is int && limit > 0, 'budget');
        state.addAll({'limit': limit, 'failures': []});
      } else if (prior == null) {
        throw const Denied(400, 'missing job');
      } else if (action == 'resume' && state['paused'] == true) {
        final limit = fields.containsKey('limit')
            ? fields['limit']
            : state['limit'];
        final resolution = fields['resolution'];
        _allowed(
          limit is int && limit > state['spent'] && _journalId(resolution),
          'resolve blockers first',
        );
        state.addAll({
          'limit': limit,
          'reasons': [],
          'failures': [],
          'paused': false,
          'resolution': String.fromCharCodes(
            (resolution as String).runes.take(500),
          ),
        });
      } else if (action == 'result' && state['paused'] == false) {
        final cost = fields['cost'], confirmed = fields['confirmed'];
        _allowed(cost is int && cost >= 0 && confirmed is bool, 'result');
        final int spent = state['spent'];
        final total = spent + (cost as int);
        _allowed(total >= spent, 'budget overflow');
        state['spent'] = total;
        if (confirmed == true) {
          state['cursor']++;
          state['failures'] = [];
        } else {
          final String failure = fields['failure'].trim();
          _allowed(failure.isNotEmpty, 'failure');
          final List previous = state['failures'];
          state['failures'] = [
            if (previous.isNotEmpty) previous.last,
            String.fromCharCodes(failure.runes.take(120)),
          ];
        }
        final reasons = lab.checkpointReasons(
          total,
          state['limit'],
          fields['unclear'] ?? false,
          state['failures'],
        );
        state['reasons'] = reasons;
        state['paused'] = reasons.isNotEmpty;
      } else if (action == 'handover' && state['paused'] == false) {
        final String owner = fields['owner'].trim();
        final role = fields['role'];
        final RowData report = fields['report'];
        _allowed(
          owner.isNotEmpty &&
              lab.workerIdentity(owner) != lab.workerIdentity(actor) &&
              ['plan', 'implement', 'review'].contains(role) &&
              role != state['role'] &&
              lab.handoverIssues(report).isEmpty,
          'handover',
        );
        state.addAll({
          'owner': owner,
          'role': role,
          'receipt': _digest(lab.canonicalEvidenceJson(report)),
        });
      } else {
        throw const Denied(400, 'invalid transition');
      }
      state['revision'] = revision + 1;
      db.execute('INSERT INTO checkpoints VALUES(?,?,?,?,?)', [
        job,
        state['revision'],
        actor,
        action,
        jsonEncode(state),
      ]);
      return state;
    });
  }

  List<RowData> history(String job) => _journal(
    file,
    (db) => [
      for (final row in db.select(
        'SELECT actor,action,payload FROM checkpoints WHERE job=? ORDER BY revision',
        [job],
      ))
        <String, dynamic>{
          'actor': row['actor'],
          'action': row['action'],
          'state': decodeUniqueJson(row['payload']),
        },
    ],
    readOnly: true,
  );
}
