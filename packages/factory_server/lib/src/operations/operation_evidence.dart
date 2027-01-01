part of '../../factory_server.dart';

const _prettyJSON = JsonEncoder.withIndent('  ');

RowData _flattenEnvironment(RowData profile) => {
  ..._projectFields(profile, ['os', 'arch', 'schema']),
  for (final section in ['tools', 'locks'])
    for (final entry in ((profile[section] ?? {}) as Map).entries)
      '$section.${entry.key}': entry.value,
};

List<String> compareEnvironments(RowData first, RowData second) {
  final a = _flattenEnvironment(first), b = _flattenEnvironment(second);
  final fields = {
    // Include reference-only tools when either stored profile supplies them.
    ...a.keys,
    ...b.keys,
    'tools.git',
    'tools.frameworkVersion',
    'tools.dartSdkVersion',
  }.sorted();
  return fields.map((key) {
    final x = a[key], y = b[key];
    final status = !_present(x) && !_present(y)
        ? 'Both sides unknown · No SDK detection'
        : x != y
        ? 'Other environment · Re-examine steps'
        : 'Equal';
    return "$key · ${_present(x) ? x : 'missing'} → ${_present(y) ? y : 'missing'} · $status";
  }).toList();
}

extension _RetryPanels on _OperationsPage {
  Future<RowData?> _currentProfile() async {
    final path = app.links()[project];
    if (path == null) return null;
    return captureEnvironment(
      packageRoot(Directory(path), app.board.projects[project]!),
    );
  }

  Future<List<RowData>> environmentDiff() async {
    _allowed(['', 'compare'].contains(op));
    final profiles = <String, RowData>{
      for (final job in await all('run'))
        if (_present(job['profile'])) job['id']: job['profile'],
      if (await _currentProfile() case final profile?) 'Current': profile,
    };
    final keys = profiles.keys.toList();
    final a = fields['Profile A'], b = fields['Profile B'];
    if (op != '') _allowed(a != b && keys.contains(a) && keys.contains(b));
    return [
      if (keys.length > 1)
        _card(
          'Choose two profiles',
          [],
          actions: [
            _button('Showing differences', 'compare', '', {
              'Profile A': keys,
              'Profile B': keys,
            }),
          ],
        ),
      if (op != '')
        _card('$a → $b', compareEnvironments(profiles[a]!, profiles[b]!)),
      for (final entry in profiles.entries)
        _card(
          entry.key,
          [
            entry.value['sha256'],
            for (final f in _flattenEnvironment(entry.value).entries)
              '${f.key} · ${f.value}',
          ],
          extra: {'export': _prettyJSON.convert(entry.value)},
        ),
      if (keys.isEmpty) _card('No checkout or saved profiles', []),
    ];
  }

  Future<List<RowData>> retryPlan() async {
    _allowed(['', 'preview', 'confirm'].contains(op));
    if (op != '') requireRole();
    final jobs = await all('run'), cards = <RowData>[];
    var found = false;
    for (final job in jobs) {
      if (!['failed', 'cancelled'].contains(job['state'])) continue;
      final id = job['id'], title = '#${job["task"]} · $id';
      final prior = jobs.firstWhereOrNull((e) => e['parent'] == id);
      if (ref == id) found = true;
      if (prior != null) {
        cards.add(_card(title, ['Subsequent operation · ${prior["id"]}']));
        continue;
      }
      if (ref != id || op == '') {
        cards.add(
          _card(
            title,
            [job['state']],
            actions: [if (operator) _button('Preview', 'preview', id)],
          ),
        );
        continue;
      }
      final (doc, token) = await approved(job['task'], actor);
      _allowed(
        token == job['approval'] && doc['commit'] == job['head'],
        'Release or Commit Modified.',
      );
      final profile = await _currentProfile();
      _allowed(profile != null, 'Working copy missing.');
      final same =
          _present(profile!['tools']['git']) &&
          const DeepCollectionEquality().equals(profile, job['profile']);
      final keep = <String>[], missing = <String>[];
      for (final step in gitChecks) {
        final result = job['results'][step];
        if (same &&
            missing.isEmpty &&
            result?['ok'] == true &&
            _present(result['end'])) {
          keep.add(step);
        } else {
          missing.add(step);
        }
      }
      _allowed(missing.isNotEmpty, 'All steps already taken.');
      final work = {'checks': missing};
      await budget(work);
      final preview = _orderHash([
        job,
        profile,
        token,
        missing,
        await get('limit', 'EUR'),
      ]);
      if (op == 'confirm') {
        _allowed(
          fields['preview'] == preview,
          'Changed environment or selection.',
        );
        final child = await enqueue(
          doc,
          token,
          parent: id,
          checks: missing,
          extra: {'expectedProfile': profile['sha256']},
        );
        cards.add(_card(title, ['Subsequent order · ${child["id"]}']));
      } else {
        cards.add(
          _card(
            title,
            [
              "Reusable · ${keep.isEmpty ? 'None' : keep.join(', ')}",
              "Requirements · ${missing.join(', ')}",
              "Estimation · ${price(work)['seconds']} s · 0 Cent EUR",
            ],
            actions: [
              _button('Subsequent order, single-row', 'confirm', id, {}, {
                'preview': preview,
              }),
            ],
          ),
        );
      }
    }
    _allowed(op == '' || found, 'Run not available.');
    return cards;
  }

  Future<List<RowData>> reproduction() async {
    _allowed(['', 'compare'].contains(op));
    final cards = <RowData>[];
    var found = false;
    for (final job in await all('run')) {
      if (job['state'] != 'failed' || !_present(job['profile'])) continue;
      for (final step in (job['results'] as Map).keys) {
        if (!gitChecks.contains(step) || job['results'][step]['ok'] != false)
          continue;
        final data = <String, dynamic>{
          'schema': 'factory.reproduction.v1',
          'run': job['id'],
          'task': job['task'],
          'version': job['version'],
          'order': job['sha'],
          'commit': job['head'],
          'profile': job['profile'],
          'step': step,
          'error': 'git-$step',
        };
        data['checksum'] = _orderHash(data);
        final lines = <Object?>[data['commit'], data['error']];
        if (op != '' && ref == data['checksum']) {
          final trial = jsonDecode(fields['Result JSON']) as RowData;
          _allowed(
            trial['origin'] == ref &&
                ['failed', 'passed'].contains(trial['state']),
          );
          _sha(trial['commit']);
          found = true;
          lines.addAll([
            trial['commit'],
            trial['state'],
            trial['error'] == data['error']
                ? 'Misrecognition is the same as'
                : 'Deviating from or corrected',
            trial['profile'] == data['profile']['sha256']
                ? 'Profile is the same'
                : 'Environment deviates',
          ]);
        }
        cards.add(
          _card(
            'Origin · ${job["id"]}',
            lines,
            extra: {'export': _prettyJSON.convert(data)},
            actions: [
              _button('Compare repetition', 'compare', data['checksum'], {
                'Result JSON': '',
              }),
            ],
          ),
        );
      }
    }
    _allowed(op == '' || found);
    return cards;
  }

  Future<List<RowData>> stableGate() async {
    requireRole(adminOnly: true);
    _allowed(
      project == 'softwarefactory',
      'Select the softwarefactory project.',
    );
    _allowed(['', 'import', 'decide'].contains(op));
    var checks = await get('stable', 'checks') ?? <String, dynamic>{};
    if (op == 'import') {
      final raw = jsonDecode(fields['Evidence of JSON']) as RowData;
      _allowed(raw['commit'] == stableCandidate);
      checks = {};
      for (final entry in (raw['checks'] as RowData).entries) {
        if (!_duties.containsKey(entry.key)) continue;
        final value = entry.value as RowData;
        _sha(value['commit']);
        _allowed(
          value['at'] is int &&
              ['real', 'simulated'].contains(value['mode']) &&
              ['passed', 'failed'].contains(value['status']) &&
              value.containsKey('reference'),
        );
        checks[entry.key] = _projectFields(value, [
          'commit',
          'mode',
          'at',
          'status',
          'reference',
        ]);
      }
      await save('stable', 'checks', checks);
    }
    final result = stableReport(stableCandidate, checks, now);
    final binding = _orderHash(result),
        open = (result['open'] as List).isNotEmpty;
    final options = ['Delays', if (!open) 'Approve'];
    if (op == 'decide') {
      final outcome = fields['Decision'],
          reason = (fields['Reason'] as String).trim();
      _allowed(
        ref == binding &&
            options.contains(outcome) &&
            reason.isNotEmpty &&
            reason.runes.length <= 500,
      );
      await save('stableDecision', binding, {
        'actor': actor['name'],
        'time': now,
        'commit': stableCandidate,
        'outcome': outcome,
        'reason': reason,
      });
    }
    final decision = await get('stableDecision', binding);
    return [
      _card(
        "2.0.0-rc.10 · ${open ? 'Deferred' : 'Manual decision needed'}",
        [
          stableCandidate,
          'Admin information · No automatic verification of origin',
          decision == null ? 'No personal decision' : jsonEncode(decision),
        ],
        extra: {
          'export': _prettyJSON.convert({...result, 'decision': decision}),
        },
        actions: [
          _button('Matrix einlesen', 'import', '', {
            'Evidence of JSON': 'commit, checks',
          }),
          _button('Documenting the decision', 'decide', binding, {
            'Decision': options,
            'Reason': '',
          }),
        ],
      ),
      for (final row in result['matrix'])
        _card(
          row['key'],
          [
            row['reason'] == '' ? 'Passed' : row['reason'],
            row['reference'],
            row['next'],
          ],
        ),
    ];
  }
}
