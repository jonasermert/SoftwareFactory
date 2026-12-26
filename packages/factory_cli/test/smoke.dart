import 'dart:convert';
import 'dart:io';
import '../lib/operator.dart';
import 'package:factory_core/factory_core.dart' show orderHash;

Future<void> main() async {
  final root = findRoot();
  final temp = Directory.systemTemp.createTempSync('factory smoke ');
  final checkout = Directory('${temp.path}/trusted checkout');
  final entry = '${root.path}/packages/factory_cli/bin/factory.dart';
  final env = {
    'FACTORY_ROOT': root.path,
    'FACTORY_LOCAL_SIGN_IN': '1',
    'FACTORY_STATE': '${temp.path}/state',
  };
  final binary = Platform.environment['FACTORY_BINARY'];
  var count = 0;
  Future<String> checked(
    String name,
    List<String> args, [
    int expected = 0,
  ]) async {
    final result = await Process.run(
      name,
      args,
      environment: env,
      workingDirectory: temp.path,
    );
    if (result.exitCode != expected) {
      throw StateError(
        '$args: ${result.exitCode} instead of $expected\n${result.stderr}\n${result.stdout}',
      );
    }
    return result.stdout as String;
  }

  Future<dynamic> cli(List<String> args, [int code = 0]) async {
    final out = await checked(binary ?? Platform.resolvedExecutable, [
      if (binary == null) entry,
      ...args,
    ], code);
    count++;
    return out.trim().isEmpty ? null : jsonDecode(out);
  }

  void verify(bool ok, String message) {
    if (!ok) throw StateError(message);
  }

  try {
    await checked('git', [
      'clone',
      '-q',
      '--no-local',
      root.path,
      checkout.path,
    ]);
    Future<String> git(List<String> args) =>
        checked('git', ['-C', checkout.path, ...args]);
    await git([
      'remote',
      'set-url',
      'origin',
      'https://github.com/jonasermert/softwarefactory.git',
    ]);
    final base = (await git(['rev-parse', 'HEAD'])).trim();
    File('${checkout.path}/sample.md').writeAsStringSync('# Example\n');
    await git(['add', 'sample.md']);
    File(
      '${checkout.path}/docs/source.md',
    ).writeAsStringSync('# Software Factory');
    await git(['add', 'docs/source.md']);
    await git([
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@localhost',
      'commit',
      '-qm',
      'feat: Example',
    ]);
    final version = await checked(binary ?? Platform.resolvedExecutable, [
      if (binary == null) entry,
      '--version',
    ]);
    verify(version.trim() == factoryVersion, 'Version');
    count++;
    await cli(['init']);
    final handoffFixture = File('${temp.path}/handoff.json');
    final events = <Map<String, dynamic>>[];
    final reference = {
      'source': 'source',
      'order': 'order',
      'commit': (await git(['rev-parse', 'HEAD'])).trim(),
    };
    var actor = 'author';
    for (final stage in ['Specifications', 'Implementation', 'QA', 'Review']) {
      final sender = actor;
      actor = actor == 'operator' ? 'reviewer' : 'operator';
      events.add({
        ...reference,
        'actor': actor,
        'sender': sender,
        'step': stage,
        'proof': 'checked',
        'reason': 'ok',
        'result': 'Accept',
      });
    }
    final handoff = {
      'schema': 'factory.handoff.v1',
      ...reference,
      'questions': [],
      'author': 'author',
      'events': events,
    };
    handoffFixture.writeAsStringSync(jsonEncode(handoff));
    await cli(['handoff', handoffFixture.path]);
    events.removeLast();
    handoffFixture.writeAsStringSync(jsonEncode(handoff));
    await cli(['handoff', handoffFixture.path], 2);
    final expected = File('${temp.path}/expected.json')
      ..writeAsStringSync('{"test":{"roles":["reviewer"]}}');
    final actual = File('${temp.path}/actual.json')
      ..writeAsStringSync('{"test":{"roles":[]}}');
    final changes = await cli(['routing', expected.path, actual.path]);
    verify(changes.single['lostReview'] == true, 'Routing regression');
    final sourcesFile = File('${temp.path}/sources.json');
    final source = {
      'path': 'docs/source.md',
      'start': 1,
      'end': 1,
      'size': 18,
      'sha256':
          '15a9742d71321edabdf26cd0fb51b5b83aa09043858e0dc1668786c46c8b90f8',
    };
    final sources = {
      'schema': 'factory.sources.v1',
      'project': 'softwarefactory',
      'commit': reference['commit'],
      'sources': [source],
    };
    sourcesFile.writeAsStringSync(jsonEncode(sources));
    await cli(['sources', sourcesFile.path, checkout.path]);
    source['size'] = 17;
    sourcesFile.writeAsStringSync(jsonEncode(sources));
    await cli(['sources', sourcesFile.path, checkout.path], 2);
    final orderSample =
        jsonDecode(
              File(
                '${root.path}/docs/contracts/orders.json',
              ).readAsStringSync(),
            )[0]['doc']
            as Map<String, dynamic>;
    orderSample
      ..remove('sha256')
      ..['scope'] = 'API backend'
      ..['limits'] = 'No release';
    orderSample['sha256'] = orderHash(orderSample);
    final orderFile = File('${temp.path}/board export.json')
      ..writeAsStringSync(jsonEncode(orderSample));
    final args = ['order', 'plan', orderFile.path, '--dart-engine'];
    final trial = (await cli(args))['plan'];
    verify(
      trial['approved'] == false &&
          trial['checks'].length == 12 &&
          !jsonEncode(trial['checks']).contains('python'),
      'Native order plan',
    );
    final defaults = (await cli(args.take(3).toList()))['plan'];
    verify(
      jsonEncode(defaults) == jsonEncode(trial),
      'Default plan differs from Dart',
    );
    final previous = (await cli([...args.take(3), '--reference']))['plan'];
    verify(
      previous['checks'].length == 4 &&
          jsonEncode(previous['checks']).contains('python'),
      'Reference order',
    );
    await cli([...args, '--reference'], 64);
    await cli([...args, '--board'], 2);
    await cli([...args, '--dart-engine'], 64);
    await cli(['order', 'read', orderFile.path, '--dart-engine'], 64);
    await cli(['access', 'init-admin', 'admin', 'unexpected'], 64);
    await cli(['access', 'init-admin', 'invalid name'], 64);
    await cli(['github', 'invalid-key'], 2);
    final tools = Directory('${temp.path}/tools')..createSync();
    final fake = File('${tools.path}/gh');
    fake.writeAsStringSync("""#!/bin/sh
echo '{"data":{"repository":{"nameWithOwner":"jonasermert/softwarefactory","defaultBranchRef":null,"issues":{"nodes":[]},"pullRequests":{"nodes":[]}}}}'
""");
    await checked('chmod', ['+x', fake.path]);
    env['PATH'] = "${tools.path}:${Platform.environment['PATH']}";
    try {
      final summary = await cli(['github', 'softwarefactory']);
      verify(
        summary['status'] == 'ok' && summary['commits'].isEmpty,
        'GitHub summary',
      );
    } finally {
      env.remove('PATH');
    }
    final task = await cli([
      'tasks',
      'add',
      'softwarefactory',
      'Acceptance',
      '--item',
      'Browser',
      '--priority',
      'high',
    ]);
    final id = task['id'].toString();
    verify(task['revision'] == 1, 'New task');
    await cli(['tasks', 'edit', id, '--state', 'doing', '--revision', '1']);
    await cli(['tasks', 'edit', id, '--state', 'done', '--revision', '1'], 1);
    final checkedTask = await cli(['tasks', 'check', id, '1']);
    verify(
      checkedTask['checklist'][0]['done'] == true &&
          checkedTask['state'] == 'doing',
      'Checkpoint and conflict',
    );
    await cli(['tasks', 'comment', id, 'Locally tested']);
    final snapshot = await cli(['tasks', 'show', id]);
    verify(snapshot['events'][0]['message'] == 'Locally tested', 'History');
    final schema = await cli(['schema-snapshot', 'state/board.sqlite3']);
    verify(
      schema['objects'].containsKey('table:tasks') &&
          !jsonEncode(schema).contains('Locally tested'),
      'Schema excludes row contents',
    );
    await cli(['schema-snapshot', 'missing.db'], 2);
    verify(
      !File('${temp.path}/missing.db').existsSync(),
      'Read-only snapshot created a database',
    );
    final sample = await cli(['lab', '276', '--example']);
    final exercise = await cli(['lab', '276']);
    verify(
      exercise['example'] &&
          exercise['result'][1] == sample['count'] &&
          exercise['result'].last == 'ok',
      'SQLite recovery fixture',
    );
    final labInput = File('${temp.path}/sample lab.json')
      ..writeAsStringSync('{"count":11}');
    final custom = await cli(['lab', '275', 'sample lab.json']);
    verify(
      !custom['example'] &&
          custom['result']['rows'] == 11 &&
          custom['result']['same'],
      'Migration parity',
    );
    labInput.writeAsStringSync('{"count":12,"count":13}');
    await cli(['lab', '275', 'sample lab.json'], 2);
    final child = await cli([
      'tasks',
      'add',
      'softwarefactory',
      'Mobil',
      '--parent',
      id,
    ]);
    verify(child['parent'] == task['id'], 'Sub-task');
    await cli(['tasks', 'archive', id]);
    final archived = await cli([
      'tasks',
      'list',
      '--archived',
      '--priority',
      'high',
    ]);
    verify(archived.single['id'] == task['id'], 'Archive');
    verify(
      (await cli(['tasks', 'restore', id]))['archived'] == false,
      'Restoration',
    );
    final doctor = await cli(['doctor']);
    verify(
      doctor['git'] == true &&
          doctor['fts5'] == true &&
          doctor['passed'] == true,
      'Doctor',
    );
    final registered = await cli([
      'projects',
      'add',
      'softwarefactory',
      checkout.path,
    ]);
    verify(
      (await cli(['projects', 'list']))['softwarefactory']['checkout'] ==
          checkout.resolveSymbolicLinksSync(),
      'Link',
    );
    final inspected = await cli(['analyze', 'softwarefactory']);
    verify(
      inspected['type'] == 'warp-factory' &&
          inspected['tests'] > 0 &&
          registered['tests'] == inspected['tests'] &&
          registered['head'] == inspected['head'],
      'Registration and analysis must inspect the same Dart suite',
    );
    final preview = await cli(['plan', 'softwarefactory']);
    verify(
      preview['status'] == 'planned' &&
          preview['factoryEngine'] == 'dart' &&
          preview['steps'].length == 12,
      'Plan',
    );
    await cli(['plan', 'softwarefactory', '--reference', '--dart-engine'], 2);
    await cli(['plan', 'softwarefactory', '--run'], 64);
    verify((await cli(['logs']) as List).isEmpty, 'Preview wrote history');
    final result = await cli([
      'run',
      'softwarefactory',
      if (Platform.environment['FACTORY_REFERENCE_TEST'] == '1')
        '--reference'
      else
        '--offline',
    ]);
    verify(result['status'] == 'passed', 'Run');
    final latest = (await cli(['status']))[0];
    verify(latest['head'] == result['head'], 'Wrong SHA');
    verify(
      (await cli(['report', '--last', '7d']))['counts']['passed'] == 1,
      'Summary',
    );
    final analytics = await cli([
      'analytics',
      '--project',
      'softwarefactory',
      '--unit',
      'week',
    ]);
    verify(
      analytics['total']['runs'] == 1 &&
          analytics['total']['EUR'] == null &&
          analytics['timeline'].length == 12,
      'Analytics',
    );
    final csv = await checked(binary ?? Platform.resolvedExecutable, [
      if (binary == null) entry,
      'analytics',
      '--format',
      'csv',
      '--unit',
      'month',
    ]);
    count++;
    verify(
      csv.contains('EURMicros') && csv.contains(',projects,softwarefactory,'),
      'CS-CIS',
    );
    await cli(['analytics', '--unit', 'year'], 2);
    final runs = File(latest['file']).parent;
    File('${runs.path}/zzz-invalid.json').writeAsStringSync('{');
    File('${runs.path}/zzz-old.json').writeAsStringSync(
      jsonEncode({
        'project': 'demobutton',
        'status': 'failed',
        'recordedAt': '2001-01-01T10:00:00Z',
      }),
    );
    verify(
      (await cli(['status']))[0]['head'] == result['head'],
      'Newest by timestamp',
    );
    verify(
      (await cli(['logs', '--status', 'failed']))[0]['project'] == 'demobutton',
      'Status filter',
    );
    verify(
      (await cli([
            'report',
            '--project',
            'demobutton',
            '--last',
            '7d',
          ]))['runs'] ==
          0,
      'Date filter',
    );
    final referenceRun = result['factoryEngine'] != 'dart';
    final release = await cli([
      'release',
      'prepare',
      'softwarefactory',
      '--base',
      base,
      '--current',
      '0.9.0',
      '--report',
      latest['file'],
      '--out',
      'release draft',
    ], referenceRun ? 0 : 1);
    final notes = File('${temp.path}/release draft/RELEASE.md');
    if (!referenceRun) {
      verify(!notes.existsSync(), 'Native self-check cannot approve a release');
    } else {
      verify(release['version'] == '0.10.0' && notes.existsSync(), 'Draft');
    }
    verify(
      (await cli(['knowledge', 'search', 'demoexpenses', 'Ledger']))[0]['id'] ==
          'ledger',
      'Search',
    );
    final indexed = await cli([
      'knowledge',
      'index',
      'softwarefactory',
      '--compact',
      '--partitioned',
    ]);
    verify(
      indexed['head'] == result['head'] &&
          indexed['files'] > 0 &&
          indexed['version'] == 2,
      'Knowledge index',
    );
    final status = await cli(['knowledge', 'status', 'softwarefactory']);
    verify(status['status'] == 'ready', 'Knowledge freshness');
    final matches = await cli([
      'knowledge',
      'find',
      'softwarefactory',
      'Test coverage',
      '--limit',
      '2',
    ]);
    verify(
      matches['hits'].isNotEmpty && matches['hits'].length <= 2,
      'Knowledge search',
    );
    final bundle = await cli([
      'knowledge',
      'bundle',
      'softwarefactory',
      'LCOV',
      '--mode',
      'literal',
    ]);
    verify(
      bundle['sources'].first['url'].contains(indexed['head']),
      'Knowledge provenance',
    );
    final example = '${root.path}/campaigns/example.yaml';
    final order = await cli(['campaign', 'plan', example]);
    verify(
      order[0]['project'] == 'demobutton' &&
          order[1]['project'] == 'demoexpenses',
      'Order',
    );
    final pending = await cli(['campaign', 'status', example]);
    verify(pending['demoexpenses']['status'] == 'no-pr', 'No PR guessed');
    final pilot = await cli(['campaign', 'refresh', example]);
    verify(
      pilot['complete'] == false && pilot['projects'][1]['status'] == 'waiting',
      'No pilot approval guessed',
    );
    final proof = await cli(['campaign', 'evidence', example], 2);
    verify(proof['evidence'] == null, 'Unfinished pilot blocked');
    await cli(['dashboard', '--container'], 64);
    await cli(['review', 'softwarefactory', '-1'], 64);
    await cli(['projects', 'remove', 'softwarefactory']);
    verify((await git(['status', '--porcelain'])).isEmpty, 'Checkout changed');
    stdout.writeln('$count CLI calls passed.');
  } finally {
    temp.deleteSync(recursive: true);
  }
}
