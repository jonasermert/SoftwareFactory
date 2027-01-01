part of '../../factory_server.dart';

extension _MoreOperations on _OperationsPage {
  Future<List<RowData>> scheduling() async {
    _allowed(['', 'target', 'offer', 'withdraw'].contains(op));
    if (op != '') {
      requireRole();
      final job = (await get('run', ref))!;
      if (op == 'withdraw') {
        _allowed(job['state'] == 'leased');
        await release(job);
        job['actual'] = 0;
        await finish(job, 'cancelled');
      } else {
        _allowed(['waiting', 'blocked'].contains(job['state']));
        await eligible(job, actor);
        if (op == 'target') {
          final os = fields['System'], arch = fields['Architecture'];
          _allowed(
            ['Linux', 'Windows', 'Darwin'].contains(os) &&
                ['arm64', 'amd64'].contains(arch),
          );
          job.addAll({
            'target': {'os': os, 'arch': arch},
            'offer': null,
          });
        } else {
          final node = (await get('machine', fields['node']))!;
          _allowed(
            job['target'] != null && (await faults(node, job, now)).isEmpty,
          );
          _allowed(
            fields['preview'] == _orderHash([job, node]),
            'Selection changed.',
          );
          job.addAll({
            'offer': node['id'],
            'issuer': actor['name'],
            'state': 'waiting',
            'reason': '',
          });
        }
        await record(job);
      }
    }
    final cards = <RowData>[];
    for (final job in await all('run')) {
      final id = job['id'],
          waiting = ['waiting', 'blocked'].contains(job['state']);
      cards.add(
        _card(
          id,
          [
            _jobStates[job['state']],
            job['reason'],
            'Machine · ${job["offer"] ?? "–"}',
            'Expiry (Unix)) · ${job["until"] ?? "–"}',
            job['target'] ?? 'Open target',
          ],
          actions: [
            if (operator && job['state'] == 'leased')
              _button('Cancel reservation', 'withdraw', id),
            if (operator && waiting)
              _button('Testing objective', 'target', id, {
                'System': ['Linux', 'Windows', 'Darwin'],
                'Architecture': ['amd64', 'arm64'],
              }),
          ],
        ),
      );
      if (!waiting || job['target'] == null) continue;
      for (final node in await all('machine')) {
        if (node['state'] == 'removed') continue;
        final issues = await faults(node, job, now);
        cards.add(
          _card(
            '${node["name"]} · $id',
            issues.isEmpty ? ['Suitable · Git available'] : issues,
            actions: [
              if (issues.isEmpty && operator)
                _button('Provide for collection', 'offer', id, {}, {
                  'node': node['id'],
                  'preview': _orderHash([job, node]),
                }),
            ],
          ),
        );
      }
    }
    return cards;
  }

  Future<List<RowData>> budgets() async {
    if (op != '') {
      requireRole(adminOnly: true);
      final code = fields['Currency'],
          seconds = int.parse(fields['Seconds']),
          cents = int.parse(fields['Cent']),
          warning = int.parse(fields['Warning off %']);
      _allowed(
        op == 'limit' &&
            ['EUR', 'USD'].contains(code) &&
            seconds > 0 &&
            seconds <= 1000000000 &&
            cents >= 0 &&
            cents <= 1000000000000 &&
            warning > 0 &&
            warning <= 100,
      );
      await save('limit', code, {
        'seconds': seconds,
        'cents': cents,
        'warning': warning,
      });
      await db.audit(
        actor['name'],
        'budget.set',
        '$project/$code/$seconds/$cents/$warning',
      );
    }
    final cards = <RowData>[
      if (admin)
        _card(
          'Change project limit',
          ['Cumulative per currency. Local Git Exams Cost 0 Cent.'],
          actions: [
            _button('Save limit', 'limit', '', {
              'Currency': ['EUR', 'USD'],
              'Seconds': '3600',
              'Cent': '1000',
              'Warning off %': '80',
            }),
          ],
        ),
    ];
    for (final code in ['EUR', 'USD']) {
      final (seconds, cents, unknown) = await totals(code);
      final limit = await get('limit', code);
      cards.add(
        _card(code, [
          'Booked and reserved · $seconds s · $cents Cent · $unknown unknown',
          if (limit == null)
            'No limit configured'
          else ...[
            'Available · ${limit["seconds"] - seconds} s · ${limit["cents"] - cents} Cent · Warning threshold ${limit["warning"]} %',
            if (unknown != 0 ||
                max(
                          seconds / limit['seconds'],
                          cents / max(limit['cents'], 1),
                        ) *
                        100 >=
                    limit['warning'])
              'Alert threshold or unexplained costs',
          ],
        ]),
      );
    }
    for (final job in await all('run')) {
      final value = await get('usage', job['id']), estimate = price(job);
      cards.add(
        _card('#${job["task"]} · ${job["id"]}', [
          'Estimation · ${estimate["seconds"]} s · ${estimate["cents"]} Cent ${estimate["currency"]}',
          if (value == null)
            'No booking yet'
          else
            '${value["reserved"] ? "Reserved" : "Measured"} · ${value["seconds"]} s · ${value["cents"] == null ? "Costs unknown" : "${value["cents"]} Cent"}',
          job['reason'],
        ]),
      );
    }
    return cards;
  }

  Future<List<RowData>> isolated() async {
    _allowed(op == '');
    final cards = <RowData>[];
    for (final job in await all('run')) {
      if (job['node'] == null) continue;
      final receipt = (await db.rows(
        "SELECT body FROM operations WHERE project=? AND kind='receipt' AND id=?",
        [project, job['id']],
      )).firstOrNull;
      cards.add(
        _card(job['id'], [
          job['node'],
          job['head'],
          job['state'],
          receipt == null
              ? 'Confirmation pending'
              : jsonDecode(receipt['body']),
          job['clean'] == true ? 'Adjusted' : 'Check for clean-up',
          ..._results(job),
        ]),
      );
    }
    return cards;
  }

  Future<List<RowData>> recovery() async {
    if (op != '') {
      requireRole();
      final job = (await get('run', ref))!;
      _allowed(job['node'] != null);
      if (op == 'cancel') {
        _allowed(job['state'] == 'remote');
        job.addAll({'cancel': true, 'last': 'Request for a cancellation'});
        await record(job);
      } else {
        _allowed(fields['Reason'] is String && job['late'] is RowData);
        final reason = (fields['Reason'] as String).trim(),
            packet = job['late'] as RowData;
        _allowed(
          reason.isNotEmpty &&
              reason.runes.length <= 500 &&
              job['state'] == 'interrupted' &&
              fields['binding'] == evidenceDigest(packet),
        );
        job.addAll({
          'reason': reason,
          'last': 'Manual decision · ${actor["name"]}',
          'decision': op,
        });
        if (op == 'adopt') {
          final (_, token) = await approved(job['task'], actor);
          _allowed(packet.containsKey('report') && job['approval'] == token);
          final node = (await get('machine', job['node']))!;
          _allowed(
            node['state'] == 'active' &&
                (await get('pair', job['node']))?['state'] == 'connected',
          );
          job['state'] = 'remote';
          await receive(job, node, packet);
        } else {
          _allowed(['retry', 'end'].contains(op));
          if (packet.containsKey('report'))
            job.addAll(_projectFields(packet['report'], ['clean', 'results']));
          await release(job);
          job['actual'] = 0;
          await finish(job, 'cancelled');
          if (op == 'retry') {
            final (doc, token) = await approved(job['task'], actor);
            _allowed(job['approval'] == token);
            await enqueue(doc, token, parent: ref);
          }
        }
        await db.audit(actor['name'], 'recovery.$op', '$ref · $reason');
      }
    }
    final cards = <RowData>[];
    for (final job in await all('run')) {
      if (job['node'] == null) continue;
      final id = job['id'], packet = job['late'];
      cards.add(
        _card(
          id,
          [
            job['node'],
            _jobStates[job['state']],
            job['last'] ?? 'No confirmation of step',
            job['reason'],
            if (job['state'] == 'interrupted' && packet == null)
              'Detection of first stop on the computer when unclear.',
            packet?['stop'],
            if (packet?['report'] != null)
              jsonEncode(packet['report']['results']),
          ],
          actions: [
            if (operator && job['state'] == 'remote' && job['cancel'] != true)
              _button('Request for a termination', 'cancel', id),
            if (operator && job['state'] == 'interrupted' && packet != null)
              for (final e in const {
                'adopt': 'Accepting the result',
                'end': 'Confirming the termination',
                'retry': 'New runs row',
              }.entries)
                if (e.key != 'adopt' || packet['report'] != null)
                  _button(
                    e.value,
                    e.key,
                    id,
                    {'Reason': ''},
                    {'binding': evidenceDigest(packet)},
                  ),
          ],
        ),
      );
    }
    return cards;
  }

  Future<List<RowData>> timeline() async {
    _allowed(op == '' || op == 'report');
    final cards = <RowData>[];
    if (op == 'report') {
      final job = (await get('run', ref))!;
      final report = {
        'run': ref,
        'head': job['head'],
        'steps': job['results'],
        'state': job['state'],
      };
      cards.add(
        _card(
          'Check report · $ref',
          [job['head'], ..._results(job)],
          extra: {'export': const JsonEncoder.withIndent('  ').convert(report)},
        ),
      );
    }
    final latest = <String, RowData>{};
    for (final row in await db.rows(
      "SELECT rowid,body FROM operations WHERE project=? AND kind='event' AND rowid>? ORDER BY rowid",
      [project, cursor],
    )) {
      final event = jsonDecode(row['body']) as RowData;
      final key =
          '${event["run"]}:${event["worker"]}:${event["state"] == "interrupted" ? "Gap" : event["step"]}';
      if (latest[key]?['end'] == null || event['end'] != null)
        latest[key] = event;
      cursor = row['rowid'];
    }
    String stamp(num time) =>
        '${DateTime.fromMillisecondsSinceEpoch((time * 1000).floor(), isUtc: true).toIso8601String().substring(0, 23)}+00:00';
    for (final e in latest.entries.sorted(
      (a, b) => b.value['start'].compareTo(a.value['start']),
    )) {
      final row = e.value, step = e.key.split(':').last;
      final end = row['end'] == null ? 'open' : stamp(row['end']);
      final duration = row['end'] == null
          ? '…'
          : '${(row["end"] - row["start"]).toStringAsFixed(3)} s';
      cards.add(
        _card(
          '#${row["task"]} v${row["version"]} · ${row["worker"]} · $step',
          [
            row['run'],
            _jobStates[row['state']],
            '${stamp(row["start"])} → $end',
            'Waiting period ${row["wait"].toStringAsFixed(2)} s · Duration $duration',
            if (row['state'] == 'interrupted') 'Gap · No final statement',
          ],
          actions: [_button('Open test report', 'report', row['run'])],
          extra: {
            'eventKey': e.key,
            'finished': row['end'] != null,
            'at': row['start'],
          },
        ),
      );
    }
    return cards;
  }
}
