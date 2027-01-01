part of '../../factory_server.dart';

String _cleanObservation(Object? text) {
  if (!_present(text) ||
      RegExp(
        r'[/\\@]|token|secret|password|bearer|[A-Za-z0-9_-]{32,}',
        caseSensitive: false,
      ).hasMatch('$text'))
    return '–';
  return String.fromCharCodes(
    '$text'.replaceAll(RegExp(r'[\r\n]'), ' ').runes.take(180),
  );
}

RowData classifyJob(RowData job) {
  final steps = ((job['steps'] ?? []) as List).where(
    (step) => _present(step['started_at']) && step['conclusion'] != 'skipped',
  );
  final code = job['conclusion'];
  final status = switch (code) {
    'cancelled' || 'skipped' || 'neutral' || 'stale' => code,
    _ when job['status'] != 'completed' =>
      job['status'] == 'in_progress' ? 'running' : 'queued',
    _ when steps.isEmpty =>
      ['failure', 'timed_out', 'startup_failure'].contains(code)
          ? 'before-steps'
          : 'unknown',
    'success' => 'passed',
    _ when steps.any((step) => step['conclusion'] == 'failure') =>
      'step-failed',
    _ => 'interrupted',
  };
  return {
    'job': _cleanObservation(job['name']),
    'state': status,
    'first': _cleanObservation(steps.firstOrNull?['name']),
    'message': _cleanObservation(job['message']),
  };
}

Future<RowData> observeRun(
  GitHubReader read,
  String repository,
  int number,
) async {
  _evidence(validRepository(repository) && number > 0);
  final prefix = 'repos/$repository/actions/runs/$number';
  final run = await read(prefix) as RowData;
  _evidence(
    run['id'] == number && run['repository']['full_name'] == repository,
  );
  final attempt = run['run_attempt'];
  _evidence(_positive(attempt));
  _sha(run['head_sha']);
  final response =
      await read('$prefix/attempts/$attempt/jobs?per_page=100') as RowData;
  final jobs = response['jobs'] as List;
  _evidence(
    jobs.length <= 100 &&
        response['total_count'] is int &&
        response['total_count'] >= jobs.length,
  );
  for (final job in jobs) {
    _evidence(job['head_sha'] == run['head_sha'] && job['run_id'] == number);
    if (job['conclusion'] == 'failure' && job['check_run_url'] is String) {
      final check = job['check_run_url'].split('/').last;
      if (RegExp(r'^[1-9][0-9]*$').hasMatch(check)) {
        try {
          final notes = await read(
            'repos/$repository/check-runs/$check/annotations?per_page=1',
          ) as List;
          if (notes.isNotEmpty) job['message'] = notes.first['message'];
        } catch (_) {
          // Annotations are optional. Keep the job outcome when they are private.
        }
      }
    }
  }
  return {
    'id': number,
    'workflow': _cleanObservation(run['name']),
    'attempt': attempt,
    'commit': run['head_sha'],
    'jobs': jobs.cast<RowData>().map(classifyJob).toList(),
    'partial': response['total_count'] > jobs.length,
  };
}

Future<RowData?> _readObservation(
  Dashboard app,
  RowData data,
  Future<RowData> Function() current,
) async {
  final page = data['page'];
  if (data['op'] != 'read' ||
      !['ci_health', 'pr_quality', 'merge_view'].contains(page))
    return null;
  final actor = await current(), project = data['project'];
  if (actor['role'] != 'admin' ||
      project is! String ||
      app.board.projects[project]?['available'] == false ||
      !app.board.projects.containsKey(project))
    throw const Denied();
  _allowed(data['fields'] is RowData);
  final raw = page == 'pr_quality'
      ? data['ref']
      : data['fields'][page == 'merge_view' ? 'PR' : 'Run ID'];
  _allowed(raw is String && RegExp(r'^[1-9][0-9]{0,16}$').hasMatch(raw));
  _allowed(
    app.desktopMode || app.github.enabled(project),
    'GitHub Read Access Not Enabled for the Project.',
  );
  final repo = app.board.projects[project]!['repository'] as String;
  _allowed(validRepository(repo));
  try {
    final number = int.parse(raw);
    if (page == 'merge_view')
      return await observePull(
        app.github.resource,
        repo,
        number,
        app.access.now,
      );
    if (page == 'pr_quality') {
      final pr =
          await app.github.resource('repos/$repo/pulls/$number') as RowData;
      _evidence(
        pr['number'] == number && pr['base']['repo']['full_name'] == repo,
      );
      final result = <String, dynamic>{};
      for (final key in ['base', 'head']) {
        _sha(pr[key]['sha']);
        result[key] = pr[key]['sha'];
      }
      return result;
    }
    return await observeRun(app.github.resource, repo, number);
  } catch (_) {
    return {
      'error': 'Checking reading rights or running · No assessment possible.',
    };
  }
}

extension _CiPanels on _OperationsPage {
  File _campaignFile(String name) =>
      File(p.join(app.index.root.path, 'campaigns', name));
  Future<List<RowData>> _observations() async {
    final records = await all('ci');
    if (project == 'softwarefactory') {
      for (final row in jsonDecode(
        _campaignFile('ci-observation.json').readAsStringSync(),
      )) {
        if (records.any((r) => r['id'] == row['id'])) continue;
        records.add({
          ...row as RowData,
          'jobs': (row['jobs'] as List)
              .cast<RowData>()
              .map(classifyJob)
              .toList(),
        });
      }
    }
    return records;
  }

  String _runLink(RowData run) =>
      'https://github.com/${app.board.projects[project]!["repository"]}/actions/runs/${run["id"]}/attempts/${run["attempt"]}';
  Future<List<RowData>> ciHealth() async {
    _allowed(['', 'read'].contains(op));
    if (op == 'read') {
      requireRole(adminOnly: true);
      _allowed(
        incoming != null && incoming!['error'] == null,
        'Checking the run or reading rights. Cause unknown.',
      );
      await save('ci', '${incoming!["id"]}-${incoming!["attempt"]}', incoming!);
    }
    return [
      if (admin)
        _card(
          'Read GitHub Actions',
          ['Only the last attempt of the selected run, maximum 100 Jobs.'],
          actions: [
            _button('Getting the run', 'read', '', {'Run ID': '50503210807'}),
          ],
        ),
      for (final run in await _observations())
        _card(
          '${run["workflow"]} · ${run["id"]} · Test ${run["attempt"]}',
          [
            run['commit'],
            if (run['partial'] == true) 'Incomplete Job List',
            for (final job in run['jobs'])
              "${job['job']} · ${job['state'] == 'before-steps' ? 'First step failed' : job['state']} · First step ${job['first']} · ${job['message'] == '–' ? 'No diagnosis' : job['message']}",
          ],
          extra: {'url': _runLink(run), 'export': _prettyJSON.convert(run)},
        ),
    ];
  }
}
