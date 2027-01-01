part of '../../factory_server.dart';

RowData serviceObjective(
  List<String> days,
  Map history,
  num target,
  int minimum,
  List maintenance,
) {
  _allowed(target > 0 && target <= 100 && minimum >= 1);
  final records = <RowData>[];
  num observed = 0, failed = 0, unknown = 0;
  for (final day in days) {
    if (maintenance.contains(day)) continue;
    final [good, total] = (history[day] ?? [0, 0]) as List;
    _allowed(
      good is num &&
          total is num &&
          good >= 0 &&
          good <= total &&
          total <= 1440,
    );
    records.add({
      'day': day,
      'success': good,
      'failed': total - good,
      'unknown': 1440 - total,
    });
    observed += total as num;
    failed += total - good;
    unknown += 1440 - total;
  }
  return {
    'observed': observed,
    'failed': failed,
    'unknown': unknown,
    'availability': observed >= minimum
        ? double.parse(
            (100 * (observed - failed) / observed).toStringAsFixed(4),
          )
        : null,
    'remaining': observed >= minimum
        ? double.parse(
            (observed * (100 - target) / 100 - failed).toStringAsFixed(3),
          )
        : null,
    'trend': records,
  };
}

List<String> overlappingRuns(
  String service,
  List<String> days,
  List maintenance,
  List incidents,
  List<RowData> runs,
  num stamp,
) {
  final ids = <String>{};
  for (final day in days) {
    if (maintenance.contains(day)) continue;
    final start =
        DateTime.parse('${day}T00:00:00Z').millisecondsSinceEpoch ~/ 1000;
    for (final row in incidents) {
      if (row['component'] != service) continue;
      final left = max<num>(row['start'], start),
          right = min<num>(row['end'] ?? start + 86400, start + 86400);
      if (left >= right) continue;
      for (final job in runs) {
        if (reports.populated(job['started']) &&
            job['started'] < right &&
            (job['ended'] ?? stamp) > left)
          ids.add(job['id']);
      }
    }
  }
  return ids.sorted();
}

const _stages = ['Investigation', 'Cause recognised', 'Observation', 'Fixed'];
const _services = [
  'api',
  'board',
  'reports',
  'catalog',
  'scheduler',
  'flutter',
];

List<String> incidentComponents(String input) {
  final keys = input.split(',').map((v) => v.trim()).toSet();
  _allowed(keys.isNotEmpty && keys.every(_services.contains));
  return keys.toList();
}

String _shortText(String value, int limit) =>
    String.fromCharCodes(value.runes.take(limit));

extension _Incidents on _OperationsPage {
  Future<List<RowData>> objectives() async {
    if (!admin)
      return [_card('Service objectives · Administrator required', [])];
    final status = await serviceStatus(app, app._sampler.port);
    final services = (status['components'] as Map).keys.cast<String>().sorted();
    if (op == 'set') {
      final String key = fields['Service'];
      final policy = objectField();
      final int days = policy['days'];
      final maintenance = policy['maintenance'] as List;
      _allowed(services.contains(key) && days >= 1 && days <= 89);
      for (final day in maintenance) {
        _allowed(
          RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(day) &&
              !day.startsWith('0000') &&
              DateTime.parse('${day}T00:00:00Z')
                  .toIso8601String()
                  .startsWith(day),
        );
      }
      serviceObjective([], {}, policy['target'], policy['minimum'], []);
      await save('slo', key, policy);
    }
    final cards = [
      _card(
        'UTC days completed',
        ['Leave out maintenance days. Missing Minutes Count Separately.'],
        actions: [
          _choice('Setting the goal', 'set', '', {
            'Service': services,
            'Enter JSON':
                '{"days":7,"target":99.5,"minimum":100,"maintenance":[]}',
          }),
        ],
      ),
    ];
    final today = DateTime.now().toUtc(), runs = await all('run');
    for (final service in services) {
      final policy = await get('slo', service);
      if (policy == null) continue;
      final days = [
        for (int i = policy['days']; i > 0; i--)
          today.subtract(Duration(days: i)).toIso8601String().substring(0, 10),
      ];
      final value = serviceObjective(
        days,
        status['history'][service] ?? {},
        policy['target'],
        policy['minimum'],
        policy['maintenance'],
      );
      final ids = overlappingRuns(
        service,
        days,
        policy['maintenance'],
        status['incidents'],
        runs,
        now,
      );
      value['overlappingRuns'] = ids;
      final current = status['components'][service];
      String display(dynamic n) => n == null ? 'None' : '$n';
      cards.add(
        _report(
          service,
          {'policy': policy, 'result': value},
          [
            "Current · ${current == null
                ? 'unknown'
                : current
                ? 'Available'
                : 'Failure to meet'}",
            "Time overlap · ${ids.isEmpty ? 'None' : ids.join(', ')}",
            value['remaining'] == null
                ? 'Too few measurements'
                : value['remaining'] < 0
                ? 'Missing target'
                : 'In budget',
            "Measured ${value['observed']} · Failure to meet the requirements ${value['failed']} · Missing ${value['unknown']}",
            "Availability ${display(value['availability'])} % · Budgetary balance ${display(value['remaining'])} Measurements",
            'Calculation · Sample × (1 − Target share - error',
            for (final row in value['trend']) _literal(row),
          ],
        ),
      );
    }
    return cards;
  }

  Future<List<RowData>> incidents() async {
    if (!admin) return [_card('Disturbances · Administrator required', [])];
    final users = await members();
    if (op == 'new') {
      final keys = incidentComponents(fields['Component']);
      final severity = _severityNames[fields['Severity']] ?? fields['Severity'];
      _allowed(
        ['low', 'high', 'critical'].contains(severity) &&
            users.containsKey(fields['Account']),
      );
      final id = _identifier();
      await save('incident', id, {
        'id': id,
        'component': keys.first,
        'components': keys,
        'owner': fields['Account'],
        'severity': severity,
        'stage': _stages.first,
        'start': now,
        'at': now,
        'notes': [],
        'draft': '',
        'published': '',
      });
    }
    final cards = [
      _card(
        'Incident history',
        [],
        actions: [
          _choice('Creating an incident', 'new', '', {
            'Component': 'api,board,catalog,reports,scheduler,flutter · Separate the relevant abbreviations with comma',
            'Severity': ['low', 'high', 'critical'],
            'Account': users.keys.sorted(),
          }),
        ],
      ),
    ];
    final rows = await all('incident');
    List<String> services(RowData row) =>
        ((row['components'] ?? [row['component']]) as List).cast<String>();
    String stage(RowData row) => _stageNames[row['stage']] ?? row['stage'];
    String severity(RowData row) =>
        _severityNames[row['severity']] ?? row['severity'];
    for (final row in rows) {
      final String key = row['id'];
      if (ref == key) {
        _allowed(fields['token'] == _orderHash(row) && row['merged'] == null);
        if (op == 'update') {
          final String internal = fields['Internal'];
          final previous = _stages.indexOf(stage(row)),
              next = _stages.indexOf(fields['Revision']);
          _allowed(
            row['end'] == null &&
                internal.trim().isNotEmpty &&
                previous >= 0 &&
                (next == previous || next == previous + 1),
          );
          row.addAll({
            'stage': fields['Revision'],
            'draft': _shortText(fields['Draft'], 400),
            'at': now,
          });
          row['notes'].add([now, actor['name'], _shortText(internal, 1000)]);
          if (row['stage'] == 'Fixed') {
            row['end'] = now;
            row['task'] = await _link(
              key,
              "Follow-up · ${services(row).join(', ')}",
              "Duration ${row['end'] - row['start']} Seconds. Responsible person ${row['owner']}. $internal",
            );
          }
        } else if (op == 'publish') {
          _allowed(
            row['draft'].trim().isNotEmpty &&
                fields['Confirmation'] == 'PUBLICATIONS',
          );
          row['published'] = row['draft'];
          for (final (i, component) in services(row).indexed) {
            await save('bulletin', i == 0 ? key : '$key-$component', {
              'component': component,
              'severity': severity(row),
              'stage': stage(row),
              'published': row['published'],
              'at': now,
            });
          }
        } else if (op == 'merge') {
          final parent = rows.firstWhereOrNull(
            (v) => v['id'] == fields['Incident'],
          );
          _allowed(
            parent != null &&
                parent['id'] != key &&
                parent['merged'] == null &&
                row['published'] == '' &&
                parent['end'] == null &&
                row['end'] == null &&
                !reports.populated(row['children']),
          );
          (parent!['children'] ??= []).add(key);
          parent['components'] = {
            ...services(parent),
            ...services(row),
          }.toList();
          parent['notes'].add([now, actor['name'], 'Reunited · $key']);
          await save('incident', parent['id'], parent);
          row['merged'] = parent['id'];
        } else {
          throw const Denied(400, 'Check input.');
        }
        await save('incident', key, row);
      }
    }
    for (final row in rows) {
      final String key = row['id'];
      final actions = <RowData>[], fixed = {'token': _orderHash(row)};
      if (row['merged'] == null) {
        if (row['end'] == null) {
          actions.add(
            _choice('Save update', 'update', key, {
              'Revision': _stages
                  .skip(_stages.indexOf(stage(row)))
                  .take(2)
                  .toList(),
              'Internal': 'Internal impact',
              'Draft': 'Public draft',
            }, fixed),
          );
        }
        if (row['draft'] != '')
          actions.add(
            _choice('Publicly release', 'publish', key, {
              'Confirmation': 'PUBLICATIONS',
            }, fixed),
          );
        final others = [
          for (final r in rows)
            if (r['id'] != key && r['merged'] == null && r['end'] == null)
              r['id'],
        ];
        if (others.isNotEmpty &&
            row['published'] == '' &&
            row['end'] == null &&
            !reports.populated(row['children'])) {
          actions.add(
            _choice('Connect multiple messages', 'merge', key, {
              'Incident': others,
            }, fixed),
          );
        }
      }
      cards.add(
        _report("${services(row).join(', ')} · ${stage(row)}", row, [
          key,
          severity(row),
          row['owner'],
          _literal(row['notes']),
          "Draft · ${row['draft']}",
          "Approved · ${row['published']}",
          row['merged'],
          if (row['end'] != null)
            "Duration ${row['end'] - row['start']} s · Task #${row['task']}",
        ], actions: actions),
      );
    }
    return cards;
  }
}
