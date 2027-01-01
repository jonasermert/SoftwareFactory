part of '../../factory_server.dart';

const _activeJobs = {
  'running',
  'cancelling',
  'interrupted',
  'leased',
  'remote',
};
const _jobStates = {
  'waiting': 'Waiting',
  'blocked': 'Blocked',
  'running': 'Running',
  'cancelling': 'Request for a cancellation',
  'cancelled': 'Cancelled',
  'failed': 'Failed',
  'passed': 'Passed',
  'interrupted': 'Interrupted · Testing required',
  'leased': 'Reserved',
  'remote': 'Started remotely',
};
void _allowed(bool ok, [String reason = 'Check input.']) {
  if (!ok) throw Denied(400, reason);
}

void _validateStep(RowData step) {
  _allowed(
    _keys(step, {'ok', 'start', 'end'}) &&
        step['ok'] is bool &&
        step['start'] is num &&
        step['end'] is num &&
        step['start'] >= 0 &&
        step['start'] <= step['end'] &&
        step['end'] < 4102444800,
  );
}

RowData verifyPacket(RowData job, RowData packet, RowData node) {
  final report = packet['report'] as RowData;
  _allowed(
    _keys(report, {
          'run',
          'node',
          'commit',
          'order',
          'profile',
          'results',
          'clean',
        }) &&
        report['clean'] is bool &&
        report['run'] == job['id'] &&
        report['node'] == job['node'] &&
        report['commit'] == job['head'] &&
        report['order'] == job['sha'] &&
        evidenceDigest(report) == packet['sha256'],
  );
  final profile = report['profile'] as RowData;
  _allowed(
    _keys(profile, {'os', 'arch', 'tools', 'schema', 'locks', 'sha256'}) &&
        profile['schema'] == 'factory.environment.v1' &&
        profile['sha256'] == evidenceDigest(profile, 'sha256') &&
        profile['os'] == node['os'] &&
        _arch(profile['arch']) == node['arch'],
  );
  final tools = profile['tools'] as RowData,
      locks = profile['locks'] as RowData;
  _allowed(
    tools.keys.every(
          {'git', 'python', 'dartSdkVersion', 'frameworkVersion'}.contains,
        ) &&
        tools.containsKey('git') &&
        tools['git'] == node['sdks']['git'] &&
        tools.values.every(
          (v) =>
              v is String && RegExp(r'^[0-9][0-9a-zA-Z.+-]{0,60}$').hasMatch(v),
        ) &&
        locks.keys.every(
          {
            'pubspec.lock',
            'package-lock.json',
            'yarn.lock',
            'pnpm-lock.yaml',
            'poetry.lock',
          }.contains,
        ) &&
        locks.values.every(
          (v) => v is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(v),
        ),
  );
  final results = report['results'] as RowData;
  final checks = (job['checks'] as List).cast<String>();
  _allowed(
    results.isNotEmpty &&
        results.length <= checks.length &&
        _keys(results, checks.take(results.length).toSet()),
  );
  for (final (i, k) in checks.take(results.length).indexed) {
    _validateStep(results[k]);
    if (results[k]['ok']) {
      _allowed(i < results.length - 1 || results.length == checks.length);
    } else {
      _allowed(i == results.length - 1);
    }
  }
  return report;
}

class _Jobs extends _Records {
  _Jobs(this.app, String project) : super(app.db, project);
  final Dashboard app;
  Future<void> erase(String kind, String id) => db.customStatement(
    'DELETE FROM operations WHERE project=? AND kind=? AND id=?',
    [project, kind, id],
  );
  Future<(RowData, String)> approved(int task, RowData actor) async {
    final card = (await app.board.graph())[task];
    _allowed(
      card != null &&
          card['project'] == project &&
          await app.versionAt(task) != null,
    );
    final entry = await app._entry(
      actor,
      card!,
      await app.checkoutHead(project),
      this,
    );
    _allowed(
      entry['status'] == 'approve' &&
          entry['stage'] == 'review' &&
          entry['document']['repository'] ==
              app.board.projects[project]!['repository'],
      'Release, Card or Commit Modified.',
    );
    return (entry['document'] as RowData, entry['token'] as String);
  }

  Future<void> eligible(RowData job, RowData actor) async {
    final (doc, token) = await approved(job['task'], actor);
    _allowed(
      job['approval'] == token &&
          job['sha'] == doc['sha256'] &&
          job['head'] == doc['commit'] &&
          job['project'] == project,
      'Renew the authorisation.',
    );
    _allowed(
      !(await all('run'))
          .any((r) => r['id'] != job['id'] && _activeJobs.contains(r['state'])),
      'The project is already reserved.',
    );
    _allowed(
      job['checks'] is List &&
          job['checks'].isNotEmpty &&
          (job['checks'] as List).every(gitChecks.contains),
    );
  }

  Future<RowData> issuer(RowData job) async {
    final account = (await db.rows(
      'SELECT * FROM accounts WHERE name=? AND enabled=1',
      [job['issuer']],
    )).firstOrNull;
    _allowed(
      account != null &&
          (account['role'] == 'admin' ||
              account['role'] == 'operator' &&
                  jsonDecode(account['projects']).contains(project)),
      'Withdrawal of the authorisation.',
    );
    return account!;
  }

  Future<RowData> enqueue(
    RowData doc,
    String token, {
    String parent = '',
    List<String> checks = gitChecks,
    RowData extra = const {},
  }) async {
    final unique = _orderHash([doc['sha256'], parent]);
    final previous = (await all('run'))
        .firstWhereOrNull((job) => job['unique'] == unique);
    if (previous != null) return previous;
    final job = <String, dynamic>{
      'id': _identifier(),
      'project': project,
      'unique': unique,
      'task': doc['taskId'],
      'version': doc['version'],
      'head': doc['commit'],
      'approval': token,
      'sha': doc['sha256'],
      'state': 'waiting',
      'created': _epoch(),
      'parent': parent,
      'checks': checks,
      'results': <String, dynamic>{},
      ...extra,
    };
    await record(job);
    return job;
  }

  RowData price(RowData job) => {
    'seconds': job['checks'].length * 5,
    'cents': job.containsKey('estimate') ? job['estimate'] : 0,
    'currency': job['currency'] ?? 'EUR',
  };
  Future<(int, int, int)> totals(String code) async {
    final rows = (await all('usage')).where((r) => r['currency'] == code);
    return (
      rows.map((r) => r['seconds'] as int).sum,
      rows.map((r) => r['cents'] as int? ?? 0).sum,
      rows.where((r) => r['cents'] == null).length,
    );
  }

  Future<void> budget(RowData job) async {
    final estimate = price(job), code = estimate['currency'];
    final limit = await get('limit', code);
    if (limit != null) {
      final (seconds, cents, unknown) = await totals(code);
      _allowed(
        unknown == 0 && estimate['cents'] != null,
        'Costs unknown · Testing required.',
      );
      _allowed(
        seconds + estimate['seconds'] <= limit['seconds'],
        'Time budget exhausted.',
      );
      _allowed(
        cents + estimate['cents'] <= limit['cents'],
        'Cost limit reached · $code',
      );
    }
  }

  Future<void> reserve(RowData job) async {
    if (await get('usage', job['id']) != null) return;
    await budget(job);
    await save('usage', job['id'], {
      ...price(job),
      'run': job['id'],
      'reserved': true,
    });
  }

  Future<void> finish(RowData job, String status) async {
    job.addAll({'state': status, 'ended': _epoch()});
    final usage = await get('usage', job['id']);
    if (usage?['reserved'] == true) {
      usage!.addAll({
        'reserved': false,
        'seconds': job['started'] == null
            ? 0
            : max(0, (job['ended'] - job['started']).ceil()),
        'cents': job['actual'] ?? (job['node'] != null ? null : 0),
      });
      await save('usage', job['id'], usage);
    }
    await record(job);
  }

  Future<int> slots(String id) async =>
      (await all('run'))
          .where((j) => j['node'] == id && _activeJobs.contains(j['state']))
          .length;
  Future<void> release(RowData job) async {
    final node = (await get('machine', job['node']))!;
    node['free'] = max(0, node['slots'] - await slots(node['id']) + 1);
    await save('machine', node['id'], node);
  }

  Future<void> expire(int now) async {
    for (final job in await all('run')) {
      if (!['remote', 'leased'].contains(job['state']) || job['until'] > now)
        continue;
      if (job['state'] == 'leased') {
        await release(job);
        job.addAll({
          'state': 'waiting',
          'reason': 'Reservation expired before departure.',
        });
        for (final key in ['node', 'offer', 'lease', 'until']) {
          job.remove(key);
        }
        await erase('usage', job['id']);
      } else {
        job.addAll({
          'state': 'interrupted',
          'reason': 'Start confirmed, result missing.',
        });
      }
      await record(job);
    }
  }

  RowData request(RowData job) => {
    'project': project,
    'actions': job['checks'],
    'sdks': {'git': ''},
    ...?job['target'] as Map?,
  };
  Future<List<String>> faults(RowData node, RowData job, int now) async {
    final limited = {
      ...node,
      'free': min(node['free'], node['slots'] - await slots(node['id'])),
    };
    final issues = nodeReasons(limited, request(job), now);
    if ((await get('pair', node['id']))?['state'] != 'connected')
      issues.add('No confirmed link');
    try {
      await budget(job);
    } on Denied catch (e) {
      issues.add(e.reason);
    }
    if (job['expectedProfile'] != null)
      issues.add('Retry requires the original local environment');
    return issues;
  }

  Future<void> receive(RowData job, RowData node, RowData packet) async {
    final report = verifyPacket(job, packet, node);
    final previous = (await db.rows(
      "SELECT body FROM operations WHERE project=? AND kind='receipt' AND id=?",
      [project, job['id']],
    )).firstOrNull;
    if (previous != null) {
      _allowed(jsonDecode(previous['body']) == packet['sha256']);
      return;
    }
    _allowed(job['state'] == 'remote');
    job.addAll({
      ..._projectFields(report, ['results', 'profile', 'clean']),
      'actual': 0,
    });
    await db.customStatement("INSERT INTO operations VALUES(?,'receipt',?,?)", [
      project,
      job['id'],
      jsonEncode(packet['sha256']),
    ]);
    await release(job);
    await finish(
      job,
      (report['results'] as Map).values.every((v) => v['ok'] == true)
          ? 'passed'
          : 'failed',
    );
  }

  Future<RowData> reconcile(RowData job, RowData node, RowData data) async {
    final action = data['op'];
    final received = job['received'] ??= <String>[];
    if (action == 'sync')
      return {'received': received, 'cancel': job['cancel'] == true};
    const keys = {
      'progress': ['step', 'value'],
      'result': ['packet'],
      'stopped': ['reason'],
    };
    _allowed(keys.containsKey(action));
    final id = evidenceDigest({
      ..._projectFields(data, keys[action]!),
      'op': action,
    });
    _allowed(data['event'] == id);
    if (!received.contains(id)) {
      _allowed(
        ['remote', 'interrupted'].contains(job['state']) && job['late'] == null,
      );
      if (action == 'progress') {
        final step = data['step'], value = data['value'];
        final results = job['results'] as RowData;
        _allowed(
          !results.containsKey(step) &&
              job['checks'].length > results.length &&
              job['checks'][results.length] == step,
        );
        _validateStep(value);
        results[step] = value;
        job['last'] = 'Confirmed · $step';
      } else if (action == 'stopped') {
        final reason = data['reason'];
        _allowed(
          reason is String &&
              reason.trim().isNotEmpty &&
              reason.trim().runes.length <= 300,
        );
        job.addAll({
          'state': 'interrupted',
          'last': 'Confirmed standstill',
          'late': {'stop': reason},
        });
      } else {
        final packet = data['packet'] as RowData;
        final report = verifyPacket(job, packet, node);
        for (final entry in (job['results'] as RowData).entries) {
          _allowed(
            const DeepCollectionEquality().equals(
              entry.value,
              report['results'][entry.key],
            ),
          );
        }
        if (job['state'] == 'interrupted' || job['cancel'] == true) {
          job.addAll({
            'state': 'interrupted',
            'last': 'Test result',
            'late': packet,
          });
        } else {
          job['last'] = 'Result confirmed';
          received.add(id);
          await receive(job, node, packet);
          return {'event': id, 'cancel': false};
        }
      }
      received.add(id);
      await record(job);
    }
    return {'event': id, 'cancel': job['cancel'] == true};
  }

  Future<RowData> protocol(RowData node, RowData data, int now) async {
    await expire(now);
    final id = data['run'];
    _allowed(id is String);
    final job = await get('run', id);
    _allowed(job != null && job['offer'] == node['id']);
    if (data['op'] == 'claim') {
      _allowed(
        ['waiting', 'blocked'].contains(job!['state']) &&
            (await faults(node, job, now)).isEmpty,
      );
      await eligible(job, await issuer(job));
      await reserve(job);
      job.addAll({
        'state': 'leased',
        'node': node['id'],
        'lease': _identifier() + _identifier().substring(0, 16),
        'until': now + 120,
        'reason': '',
      });
      node['free']--;
      await save('machine', node['id'], node);
      await record(job);
      return _projectFields(job, [
        'id',
        'head',
        'task',
        'version',
        'sha',
        'checks',
        'lease',
        'until',
      ]);
    }
    _allowed(
      job!['node'] == node['id'] &&
          job['lease'] is String &&
          job['lease'] == data['lease'],
    );
    if (data['op'] == 'begin') {
      final usage = await get('usage', id);
      _allowed(usage?['reserved'] == true);
      final limit = await get('limit', usage!['currency']);
      if (limit != null) {
        final (seconds, cents, unknown) = await totals(usage['currency']);
        _allowed(
          unknown == 0 &&
              seconds <= limit['seconds'] &&
              cents <= limit['cents'],
          'Limit changed.',
        );
      }
      _allowed(
        job['state'] == 'leased' &&
            job['until'] > now &&
            nodeReasons({...node, 'free': 1}, request(job), now).isEmpty,
      );
      await eligible(job, await issuer(job));
      job.addAll({'state': 'remote', 'started': now, 'until': now + 120});
      await record(job);
      return {'state': 'remote'};
    }
    return reconcile(job, node, data);
  }
}

extension Nodes on Dashboard {
  Future<RowData> nodeRequest(RowData data) => db.write(() async {
    final project = data['project'],
        id = data['node'],
        token = data['token'],
        now = access.now();
    _allowed(
      [
        project,
        id,
        token,
      ].every((v) => v is String && v.isNotEmpty && v.length <= 128),
    );
    _allowed(
      board.projects.containsKey(project) &&
          board.projects[project]!['available'] != false,
    );
    final records = _Jobs(this, project);
    final pair = await records.get('pair', id),
        node = await records.get('machine', id);
    if (pair == null ||
        node == null ||
        node['state'] != 'active' ||
        token.length < 40)
      throw const Denied();
    bool equal(String key, String value) =>
        pair[key] is String &&
        _equal(utf8.encode(pair[key]), utf8.encode(_digest(value)));
    if (data['op'] == 'accept') {
      if (pair['state'] != 'invited' ||
          now >= pair['expires'] ||
          data['code'] is! String ||
          !equal('invitation', data['code']))
        throw const Denied();
      if (data.containsKey('capabilities')) {
        final caps = nodeCapabilities(data['capabilities']);
        node.addAll(caps);
        node['free'] = min(node['free'], caps['slots']);
      }
      final mark = _digest(token).substring(0, 16);
      await records.save('pair', id, {
        'state': 'pending',
        'expires': pair['expires'],
        'credential': _digest(token),
        'mark': mark,
      });
      node.addAll({'verified': false, 'seen': 0});
      await records.save('machine', id, node);
      await db.audit(id, 'node.accepted', '$project/$id');
      return {'mark': mark};
    }
    if (pair['state'] != 'connected' || !equal('credential', token))
      throw const Denied();
    if (data['op'] == 'heartbeat') {
      nodeHeartbeat(node, data, now);
      final caps = nodeCapabilities(data['capabilities']);
      if (caps.keys.any(
        (key) => !const DeepCollectionEquality().equals(caps[key], node[key]),
      )) {
        node.addAll(caps);
        node['verified'] = false;
      }
      node.addAll({'seen': now, 'free': min(node['slots'], node['free'])});
      await records.save('machine', id, node);
      return {'state': 'connected', 'verified': node['verified']};
    }
    return records.protocol(node, data, now);
  });
}

extension _RecordJobs on _Records {
  Future<void> record(RowData job) async {
    final start = job['started'] ?? job['created'];
    Future<void> emit(
      String step,
      String worker,
      num from,
      num? end,
      String state,
    ) async {
      _allowed(
        (gitChecks.contains(step) || step == 'run') &&
            _jobStates.containsKey(state) &&
            (end == null || end >= from),
      );
      final event = {
        'run': job['id'],
        'task': job['task'],
        'version': job['version'],
        'worker': worker,
        'step': step,
        'start': from,
        'end': end,
        'state': state,
        'wait': max(0, start - job['created']),
      };
      final key = evidenceDigest(event);
      if (await get('event', key) == null) await save('event', key, event);
    }

    for (final item in (job['results'] as Map).entries) {
      if (gitChecks.contains(item.key))
        await emit(
          item.key,
          'qa',
          item.value['start'],
          item.value['end'],
          item.value['ok'] ? 'passed' : 'failed',
        );
    }
    if (job['active'] != null)
      await emit(job['active'], 'qa', job['stepStart'], null, 'running');
    await emit('run', 'foreman', start, job['ended'], job['state']);
    await save('run', job['id'], job);
  }
}
