part of '../../factory_server.dart';

const _deviceKinds = {'Android', 'Android-Emulator', 'iOS', 'iOS-Simulator'};
const _sizes = {'compact', 'medium', 'wide'};
String _screenName(String value) =>
    const {'kompakt': 'compact', 'mittel': 'medium', 'breit': 'wide'}[value] ??
    value;
String _alias(List<int> key, String value, int size) =>
    Hmac(sha256, key).convert(utf8.encode(value)).toString().substring(0, size);
bool _freshDevice(int stamp, num observed) =>
    stamp >= observed && stamp - observed < 300;
bool deviceReady(RowData item, RowData? node, int stamp) =>
    item['recheck'] != true &&
    node != null &&
    node['state'] == 'active' &&
    node['verified'] == true &&
    _freshDevice(stamp, node['seen']) &&
    _freshDevice(stamp, item['observed'] ?? 0) &&
    item['online'] == true &&
    item['authorized'] == true &&
    (!item['kind'].startsWith('iOS') || node['os'] == 'Darwin');

void _checkTarget(RowData row) {
  row['screen'] = _screenName(row['screen']);
  _allowed(
    _deviceKinds.contains(row['kind']) &&
        _sizes.contains(row['screen']) &&
        RegExp(r'^[0-9.]{1,14}$').hasMatch(row['system']),
  );
}

bool _matchesDevice(RowData target, RowData device) =>
    device['tests'].contains('integration') &&
    _screenName(target['screen']) == _screenName(device['screen']) &&
    target['system'] == device['system'] &&
    target['kind'] == device['kind'];

List<RowData> validateMatrix(List values) {
  _allowed(values.isNotEmpty && values.length <= 30);
  final keys = <String>{};
  final rows = <RowData>[];
  for (final value in values) {
    final row = RowData.from(value);
    _allowed(_keys(row, {'kind', 'system', 'screen'}));
    _checkTarget(row);
    _allowed(keys.add(_orderHash(row)), 'Double combination');
    rows.add(row);
  }
  return rows;
}

extension _DeviceMatrix on _OperationsPage {
  // A run belongs to one reservation, even when the checkout has moved
  // since the request. Finish the job and history in the same transaction
  // as the release, before another reservation can reinstate eligibility.
  Future<void> _releasePending(String device) async {
    final rows = await db.rows(
      "SELECT id,body FROM operations WHERE project=? AND kind='deviceJob'",
      [project],
    );
    for (final row in rows) {
      final job = jsonDecode(row['body']) as RowData;
      if (job['device'] != device || job['state'] != 'pending') continue;
      job['state'] = 'cancelled';
      await save('deviceJob', row['id'], job);
      await save('deviceHistory', job['id'], job);
    }
  }

  Future<List<RowData>> equipment() async {
    final machines = {
      for (final m in await all('machine'))
        if (m['state'] != 'removed') m['id']: m,
    };
    final cards = <RowData>[];
    if (admin && machines.isNotEmpty) {
      cards.add(
        _card(
          'Device profile',
          ['Use only a local alias ID. No serial number or device name.'],
          actions: [
            _choice('Take over the status of the device', 'import', '', {
              'Machine': machines.keys.toList(),
              'Profile JSON': '{"alias":"a1","kind":"Android","system":"15","screen":"compact","tests":["integration"],"online":true,"authorized":true}',
            }),
          ],
        ),
      );
    }
    if (op == 'import') {
      requireRole(adminOnly: true);
      final host = fields['Machine'], item = objectField('Profile JSON');
      _checkTarget(item);
      _allowed(
        machines.containsKey(host) &&
            item['alias'] is String &&
            item['tests'] is List &&
            item['tests'].every(
              {
                'integration',
                'golden',
                'performance',
                'accessibility',
              }.contains,
            ) &&
            item['online'] is bool &&
            item['authorized'] is bool,
      );
      final String salt =
          await stored('deviceSalt', 'private') ??
          '${_identifier()}${_identifier()}';
      await save('deviceSalt', 'private', salt);
      final id = _alias(utf8.encode(salt), "$host:${item['alias']}", 16);
      final old = await get('device', id);
      final observed = item['observed'] ?? now;
      _allowed(observed is int && _freshDevice(now, observed));
      await save('device', id, {
        ..._projectFields(item, [
          'kind',
          'screen',
          'system',
          'tests',
          'online',
          'authorized',
        ]),
        'id': id,
        'observed': observed,
        'node': host,
        'owner': old?['owner'],
        'recheck':
            old?['recheck'] == true || !item['authorized'] || !item['online'],
      });
    }
    if (op == 'clean') {
      requireRole(adminOnly: true);
      final item = await get('device', ref);
      _allowed(
        item != null &&
            item['recheck'] == true &&
            item['owner'] == null &&
            fields['Confirmation'] == 'CLEANED' &&
            deviceReady(
              {...item, 'recheck': false},
              machines[item['node']],
              now,
            ),
      );
      await save('device', ref, {...item!, 'recheck': false, 'checkedAt': now});
    }
    final devices = await all('device');
    for (final item in devices) {
      final String id = item['id'];
      final ok = deviceReady(item, machines[item['node']], now);
      if (ref == id && ['reserve', 'free'].contains(op)) {
        if (op == 'reserve') {
          _allowed(ok && item['owner'] == null);
          item['owner'] = actor['name'];
        } else {
          _allowed(
            item['owner'] != null && (admin || item['owner'] == actor['name']),
          );
          await _releasePending(id);
          item['owner'] = null;
        }
        await save('device', id, item);
      }
      final used = item['owner'] != null, clean = item['recheck'] == true;
      final state = clean
          ? 'Check for clean-up'
          : now - (item['observed'] ?? 0) >= 300
          ? 'Renew the status of the device'
          : !ok
          ? 'Locked'
          : used
          ? 'Reserved'
          : 'Available';
      cards.add(
        _card(
          "$id · ${item['kind']}",
          [
            item['system'],
            _screenName(item['screen']),
            item['node'],
            item['tests'].join(', '),
            state,
          ],
          actions: [
            if (operator && ok && !used)
              _choice('Reserves', 'reserve', id)
            else if (used && (admin || item['owner'] == actor['name']))
              _choice('Approve', 'free', id),
            if (admin && clean && !used)
              _choice('Confirming clean-up', 'clean', id, {
                'Confirmation': 'CLEANED',
              }),
          ],
        ),
      );
    }
    if (devices.isEmpty)
      cards.add(
        _card('Equipment proof missing', [
          'iOS Requires a confirmed macOS-Machine.',
        ]),
      );
    return cards;
  }

  Future<List<RowData>> deviceMatrix() async {
    final jobAction = const {'request', 'cancel', 'result'}.contains(op);
    final tree = await linkedTree();
    if (jobAction) _allowed(tree != null);
    if (tree == null) return [_card('Working copy missing', [])];
    final head = tree.head;
    final folder = (app.board.projects[project]!['directory'] as String? ?? '.')
        .replaceAll(RegExp(r'^[./]+|[./]+$'), '');
    final prefix = folder.isEmpty
        ? 'integration_test/'
        : '$folder/integration_test/';
    final paths = tree.files.keys
        .where((path) => path.startsWith(prefix) && path.endsWith('_test.dart'))
        .toList();
    final cards = <RowData>[];
    if (operator && paths.isNotEmpty) {
      cards.add(
        _card(
          'Define matrix',
          [],
          actions: [
            _choice('Preview', 'plan', '', {
              'Test': paths,
              'Objectives JSON':
                  '[{"kind":"Android","system":"15","screen":"compact"}]',
            }),
          ],
        ),
      );
    }
    final devices = [
      for (final d in await all('device'))
        if (deviceReady(d, await get('machine', d['node']), now)) d,
    ];
    final pending = (await all('deviceJob'))
        .where((j) => j['state'] == 'pending' && j['commit'] == head);
    String describe(RowData target) =>
        "{${target.entries.map((e) => "'${e.key}': '${e.value}'").join(', ')}}";
    if (op == 'plan' || op == 'confirm') {
      _allowed(paths.contains(fields['Test']));
      final rows = validateMatrix(jsonDecode(fields['Objectives JSON']));
      if (op == 'plan') {
        final busy = pending.map((j) => j['device']).toSet();
        final available = devices.where(
          (d) =>
              (d['owner'] == null || d['owner'] == actor['name']) &&
              !busy.contains(d['id']),
        );
        cards.add(
          _report(
            'Preview',
            rows,
            [
              for (final target in rows)
                '${describe(target)} · ${available.where((d) => _matchesDevice(target, d)).length} Available',
            ],
            actions: [
              _choice('Storage of the matrix', 'confirm', head, {}, fields),
            ],
          ),
        );
        return cards;
      }
      _allowed(ref == head);
      _allowed(pending.isEmpty, 'Ending open runs first');
      await save('matrix', head, {'test': fields['Test'], 'rows': rows});
    }
    final plan = await get('matrix', head);
    if (jobAction) {
      _allowed(
        plan != null &&
            (plan['rows'] as List).any(
              (target) => ref == _orderHash([head, plan['test'], target]),
            ),
        'No matching target in the current matrix',
      );
    }
    if (plan == null)
      return cards..add(_card('No current matrix', [head, ...paths]));
    var passed = 0;
    for (final target in plan['rows']) {
      final key = _orderHash([head, plan['test'], target]);
      final eligible = [
        for (final d in devices)
          if (_matchesDevice(target, d) && d['owner'] == actor['name']) d['id'],
      ];
      var job = await get('deviceJob', key);
      if (ref == key && op == 'request') {
        _allowed(
          eligible.contains(fields['Device']) &&
              (job == null || ['failed', 'cancelled'].contains(job['state'])),
        );
        _allowed(
          !pending.any((j) => j['device'] == fields['Device']),
          'Equipment under control',
        );
        job = {
          'owner': actor['name'],
          'commit': head,
          'id': _identifier(),
          'device': fields['Device'],
          'test': plan['test'],
          'state': 'pending',
        };
        await save('deviceJob', key, job);
      }
      if (ref == key && (op == 'cancel' || op == 'result')) {
        _allowed(
          job != null &&
              job['state'] == 'pending' &&
              (job['owner'] == actor['name'] || admin && op == 'cancel'),
        );
        if (op == 'result') {
          final report = objectField('Result JSON');
          _allowed(
            eligible.contains(job!['device']) &&
                [
                  'commit',
                  'id',
                  'device',
                  'test',
                ].every((k) => report[k] == job![k]),
          );
          _allowed(['passed', 'failed', 'cancelled'].contains(report['state']));
          job['state'] = report['state'];
        } else {
          job!['state'] = 'cancelled';
        }
        await save('deviceJob', key, job);
        await save('deviceHistory', job['id'], job);
      }
      final actions = <RowData>[];
      if (job?['state'] == 'passed') {
        passed++;
      } else if (job?['state'] == 'pending') {
        if (admin || job!['owner'] == actor['name']) {
          actions.add(
            _choice('Documentation of the termination', 'cancel', key),
          );
          if (eligible.contains(job!['device']))
            actions.add(
              _choice('Accepting the result', 'result', key, {
                'Result JSON': 'Run report',
              }),
            );
        }
      } else if (eligible.isNotEmpty && operator) {
        actions.add(
          _choice('Request for combination', 'request', key, {
            'Device': eligible,
          }),
        );
      }
      cards.add(
        _report(describe(target), job ?? target, [
          plan['test'],
          job == null ? 'Open' : "${job['id']} · ${job['state']}",
          job?['state'],
          if (eligible.isEmpty) 'Device missing or not reserved',
        ], actions: actions),
      );
    }
    cards.add(_card("$passed of ${plan['rows'].length} passed", [head]));
    return cards;
  }
}
