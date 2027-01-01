part of '../../factory_server.dart';

class _StarterQueue {
  _StarterQueue(this.host);
  final StarterHost host;
  final jobs = <(String, int, String), _StarterBuild>{};
  bool closed = false;
  Future<void> close() async {
    closed = true;
    for (final job in jobs.values) {
      job.discard();
    }
    await Future.wait([
      for (final job in jobs.values)
        if (job.run != null) job.run!,
    ]);
    jobs.clear();
  }
}

bool _volatileStarter(String path) =>
    path == 'android/local.properties' ||
    path.endsWith('/Generated.xcconfig') ||
    path.endsWith('/flutter_export_environment.sh') ||
    p.posix
        .dirname(path)
        .split('/')
        .any({'.dart_tool', 'build', '.idea', 'ephemeral'}.contains);

RowData starterManifest(
  RowData item,
  RowData plan,
  RowData sdk,
  Map<String, String> inventory,
) {
  Map<String, String> files(bool local) => {
    for (final e in inventory.entries)
      if (_volatileStarter(e.key) == local) e.key: e.value,
  };
  final inputs = {
    'template': _orderHash(item),
    'version': item['version'],
    'parameters': plan,
    'generator': 'factory.flutter.starter.v1',
    'sdk': sdk,
  };
  final stable = files(false);
  return {
    'inputs': inputs,
    'files': stable,
    'volatile': files(true),
    'sha256': _orderHash([inputs, stable]),
  };
}

RowData compareStarters(RowData a, RowData b) {
  List<String> differences(String group) {
    final x = a[group] as RowData, y = b[group] as RowData;
    return {...x.keys, ...y.keys}.where((k) => x[k] != y[k]).sorted();
  }

  final same = const DeepCollectionEquality().equals(a['inputs'], b['inputs']);
  final changes = differences('files');
  return {
    'comparable': same,
    'reproduced': same && changes.isEmpty,
    'changed': changes,
    'volatile': differences('volatile'),
  };
}

extension _StarterGeneration on _OperationsPage {
  Future<void> _stillAdmin() async {
    final who = await reauthorize!();
    _allowed(
      who['name'] == actor['name'] &&
          who['sid'] == actor['sid'] &&
          who['role'] == 'admin',
      'Session changed.',
    );
  }

  Future<List<RowData>> _starterActions(
    String id,
    RowData item,
    RowData plan,
  ) async {
    if (!admin) return [];
    final queue = app._starterQueue;
    final key = (project, actor['sid'] as int, id);
    var job = queue.jobs[key];
    final active = ref == id, token = _orderHash(plan), cards = <RowData>[];
    if (active && op == 'generate') {
      _allowed(
        !queue.closed && fields['token'] == token && job?.busy != true,
        'Draft modified or discarded before the previous run.',
      );
      final created = _StarterBuild(queue.host, item, plan);
      job = created;
      afterCommit = () {
        if (!queue.closed) {
          queue.jobs[key] = created;
          created.run = created.start();
        }
      };
    }
    if (active && op == 'discard') {
      _allowed(job != null && job.id == fields['run'] && job.busy);
      job!.discard();
    }
    cards.add(
      _card(
        "Flutter project · ${plan['package']}",
        [
          job?.state ?? 'Not yet launched',
          job?.error,
          'Get status via updates · Preview 30 Minutes',
        ],
        actions: [
          if (job == null || !job.busy)
            _choice('Isolated', 'generate', id, {}, {'token': token})
          else
            _choice('Breaking off or discarding', 'discard', id, {}, {
              'run': job.id,
            }),
        ],
      ),
    );
    if (job == null || !['ready', 'Acquisition'].contains(job.state)) {
      _allowed(!active || !['install', 'recordBuild'].contains(op));
      return cards;
    }
    final name = job.plan['package'];
    cards.add(
      _report(
        'Generation · $name',
        {'run': job.id, 'sdk': job.sdk, 'files': job.files},
        [
          job.sdk['version'],
          '${job.files.length} Files',
          ...job.files.keys.take(20),
        ],
      ),
    );
    if (!const DeepCollectionEquality().equals(job.plan, plan)) {
      _allowed(
        !active || !['install', 'recordBuild'].contains(op),
        'Draft modified · Renew the preview',
      );
      return cards..add(_card('Draft modified · Renew the preview', []));
    }
    if (active && op == 'install') {
      _allowed(
        fields['Package'] == name &&
            job.state == 'ready' &&
            fields['token'] == job.binding,
        'Repeat package names for confirmation.',
      );
      await job.verify();
      await _stillAdmin();
      job.install(fields['token']);
    }
    if (job.state == 'Acquisition') {
      cards.add(
        _card('Project taken over · $name', [
          'Target · FACTORY_STARTER_ROOT/$name',
          'After own Git-Commit and Origin assignment, the registration from phase 96 check.',
          "factory onboard PATH OWNER/REPO --key ${name.replaceAll('_', '-')} --scope ZIEL",
        ]),
      );
    } else {
      cards.add(
        _card(
          'Check of takeover',
          [
            'Target · FACTORY_STARTER_ROOT/$name',
            job.binding,
            'Only in a free folder. The project name confirms the takeover.',
          ],
          actions: [
            _choice(
              'Taking over the project',
              'install',
              id,
              {'Package': name},
              {'token': job.binding},
            ),
          ],
        ),
      );
    }
    final record = starterManifest(item, plan, job.sdk, job.files);
    final historyKey = _orderHash([actor['name'], id, name]);
    final history =
        ((await stored('starterEvidence', historyKey) ?? []) as List)
            .cast<RowData>();
    final run = job.id;
    if (active && op == 'recordBuild') {
      _allowed(fields['run'] == run);
      await job.verify();
      await _stillAdmin();
      if (!history.any((r) => r['run'] == run)) {
        history.insert(0, {'run': run, 'created': now, 'manifest': record});
        await save('starterEvidence', historyKey, history.take(10).toList());
      }
    }
    final previous = history.firstWhereOrNull((v) => v['run'] != run);
    final result = previous == null
        ? null
        : compareStarters(previous['manifest'], record);
    final status = result == null
        ? 'Save second run for comparison'
        : !result['comparable']
        ? 'Entries different from'
        : result['reproduced']
        ? 'Stable files reproduced'
        : 'Derogation';
    cards.add(
      _report(
        'Origin · $status',
        {
          'run': run,
          'manifest': record,
          'previous': previous?['run'],
          'comparison': result,
        },
        [
          record['sha256'],
          '${min(10, history.length)} Stored runs',
          if (result != null) ...[
            "Different files · ${_literal(result['changed'])}",
            "Local deviations · ${_literal(result['volatile'])}",
          ],
        ],
        actions: [
          _choice('Save the run as proof', 'recordBuild', id, {}, {'run': run}),
        ],
      ),
    );
    return cards;
  }
}
