import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

const _health = 'sfHealthCheck001';
const _jobs = [
  'agents',
  'dependencies',
  'health',
  'issues',
  'notifications',
  'pulls',
  'quality',
  'release',
];

String _randomHex(int bytes) {
  final random = Random.secure();
  return List.generate(
    bytes,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

/// Validate the actual HTTP node output, never a success message in a log.
bool healthyExecution(String output) {
  try {
    // n8n 2.x prints broker startup messages before the raw execution object.
    final start = RegExp(r'^\{', multiLine: true).firstMatch(output);
    if (start == null) return false;
    final report = jsonDecode(output.substring(start.start));
    if (report['status'] != 'success' || report['finished'] != true)
      return false;
    final result = report['data']['resultData'];
    if (result['error'] != null ||
        result['lastNodeExecuted'] != 'Factory health')
      return false;
    final run = result['runData']['Factory health'].single;
    if (run['error'] != null || run['executionStatus'] != 'success')
      return false;
    final body = run['data']['main'].single.single['json'];
    return body is Map && body.length == 1 && body['status'] == 'ok';
  } catch (_) {
    return false;
  }
}

typedef Compose = Future<String> Function(
  Directory dir,
  Map<String, String> env,
  List<String> args,
);

Future<String> _compose(
  Directory dir,
  Map<String, String> env,
  List<String> args,
) async {
  final proc = await Process.start(
    'docker',
    ['compose', ...args],
    workingDirectory: dir.path,
    environment: env,
    includeParentEnvironment: false,
  );
  final output = proc.stdout
      .transform(const Utf8Decoder(allowMalformed: true))
      .join();
  final errors = proc.stderr.drain<void>();
  await proc.stdin.close();
  final code = await proc.exitCode.timeout(
    const Duration(minutes: 10),
    onTimeout: () {
      proc.kill(ProcessSignal.sigkill);
      return -1;
    },
  );
  await errors;
  final text = await output;
  if (code != 0) throw StateError('Compose command failed ($code)');
  return text;
}

/// Uses prebuilt local images and disposable state. Never operates on a running project.
Future<void> checkSidecar(String image, {Compose compose = _compose}) async {
  if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._:/@-]+$').hasMatch(image)) {
    throw ArgumentError('Set N8N_IMAGE to a reviewed local image');
  }
  final root = Directory.systemTemp.createTempSync('factory-automation-');
  final name = 'sf-n8n-${_randomHex(12)}';
  final env = {
    for (final k in const [
      'PATH',
      'HOME',
      'USERPROFILE',
      'SystemRoot',
      'DOCKER_CONFIG',
      'XDG_RUNTIME_DIR',
    ])
      if (Platform.environment[k] != null) k: Platform.environment[k]!,
    'N8N_IMAGE': image,
    'N8N_ENCRYPTION_KEY': _randomHex(32),
    'FACTORY_ARCH': Platform.environment['FACTORY_ARCH'] ?? 'amd64',
  };
  Future<String> invoke(List<String> args) => compose(root, env, [
    '-p',
    name,
    '-f',
    'compose/compose.dart.yaml',
    '-f',
    'compose/compose.n8n.yaml',
    '-f',
    'isolate.yaml',
    '--profile',
    'automation',
    ...args,
  ]);
  Future<String> cli(List<String> args) => invoke([
    'run',
    '--rm',
    '--no-deps',
    '--pull',
    'never',
    '-T',
    'n8n',
    ...args,
  ]);
  try {
    Directory('${root.path}/compose').createSync();
    for (final file in [
      'compose/compose.dart.yaml',
      'compose/compose.n8n.yaml',
    ]) {
      File(file).copySync('${root.path}/$file');
    }
    File('${root.path}/isolate.yaml').writeAsStringSync('''
services:
  dashboard:
    ports: !reset []
  n8n:
    ports: !reset []
    environment:
      N8N_LOG_LEVEL: info
      N8N_VERSION_NOTIFICATIONS_ENABLED: "false"
      N8N_COMMUNITY_PACKAGES_ENABLED: "false"
networks:
  default:
    internal: true
''');
    Directory('${root.path}/.factory/runs').createSync(recursive: true);
    const folder = 'infrastructure/n8n/workflows';
    Directory('${root.path}/$folder').createSync(recursive: true);
    for (final job in _jobs) {
      final file = '$folder/factory-$job.json';
      final workflow = jsonDecode(File(file).readAsStringSync());
      if (workflow['active'] != false) throw StateError('Active workflow');
      if (job == 'health') workflow['id'] = _health;
      File('${root.path}/$file').writeAsStringSync(jsonEncode(workflow));
    }
    await invoke(['config', '--quiet']);
    try {
      await invoke([
        'up',
        '--no-build',
        '--pull',
        'never',
        '-d',
        '--wait',
        'dashboard',
      ]);
      final imported = await cli([
        'import:workflow',
        '--separate',
        '--input=/workflows',
      ]);
      if (!imported.contains(
        'Successfully imported ${_jobs.length} workflows',
      )) {
        throw StateError('Expected every workflow to import');
      }
      // A new one-off container can only find the ID in the persisted database.
      final response = await cli(['execute', '--id=$_health', '--rawOutput']);
      if (!healthyExecution(response))
        throw StateError('Missing successful Factory health response');
    } finally {
      await invoke(['down', '--volumes', '--remove-orphans']);
    }
  } finally {
    root.deleteSync(recursive: true);
  }
}

Future<void> main() async {
  try {
    await checkSidecar(Platform.environment['N8N_IMAGE'] ?? '');
    stdout.writeln('n8n import, persistence and Shelf health passed');
  } catch (_) {
    stderr.writeln(
      'n8n check failed. Verify local images, Compose support and Docker availability.',
    );
    exitCode = 1;
  }
}
