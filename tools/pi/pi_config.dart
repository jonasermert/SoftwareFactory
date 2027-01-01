import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:factory_core/web_manifest.dart';

import '../containers/container_inputs.dart';

const boardVolume = 'softwarefactory-dart_dart-board';
const automationVolume = 'n8n-pi_n8n_data';
const jobs = [
  'health',
  'agents',
  'notifications',
  'issues',
  'pulls',
  'quality',
  'dependencies',
  'release',
];
const templates = 'softwarefactory/infrastructure/n8n/workflows';

class PiError implements Exception {
  const PiError(this.message);
  final String message;
  @override
  String toString() => message;
}

void require(bool ok, String message) {
  if (!ok) throw PiError(message);
}

String randomHex(int length) {
  final source = Random.secure();
  return List.generate(
    length,
    (_) => source.nextInt(16).toRadixString(16),
  ).join();
}

String digest(String value) => sha256.convert(utf8.encode(value)).toString();
bool validKey(String text) => RegExp(r'^[a-f0-9]{64}$').hasMatch(text);
bool absent(String path) =>
    FileSystemEntity.typeSync(path, followLinks: false) ==
    FileSystemEntityType.notFound;

File regular(String path) {
  final f = File(path);
  require(
    FileSystemEntity.typeSync(path, followLinks: false) ==
            FileSystemEntityType.file &&
        f.resolveSymbolicLinksSync() == f.absolute.path,
    'Keine reguläre Datei: $path',
  );
  return f;
}

void directory(String path, {bool private = false}) {
  if (absent(path)) Directory(path).createSync();
  require(
    FileSystemEntity.typeSync(path, followLinks: false) ==
            FileSystemEntityType.directory &&
        Directory(path).resolveSymbolicLinksSync() ==
            Directory(path).absolute.path,
    'Ungültiges Verzeichnis: $path',
  );
  if (private) permissions(path, '700');
}

void permissions(String path, String mode) {
  require(
    Process.runSync('chmod', ['--', mode, path]).exitCode == 0,
    'Dateirechte konnten nicht gesetzt werden.',
  );
}

void writeAtomic(String path, String text, {String mode = '600'}) {
  if (!absent(path)) regular(path);
  final tmp = File('.pi/tmp-${randomHex(24)}')..createSync(exclusive: true);
  try {
    tmp.writeAsStringSync(text, flush: true);
    permissions(tmp.path, mode);
    tmp.renameSync(path);
  } finally {
    if (tmp.existsSync()) tmp.deleteSync();
  }
}

Map<String, String> configuration(String text) {
  const fields = {
    'FACTORY_N8N_PROJECT',
    'FACTORY_N8N_SHA256',
    'N8N_IMAGE',
    'N8N_WEBHOOK_URL',
    'N8N_ENCRYPTION_KEY',
    'FACTORY_N8N_COMMIT',
  };
  final values = <String, String>{};
  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final at = line.indexOf('=');
    require(at > 0, 'Ungültige .env-Zeile.');
    final name = line.substring(0, at), value = line.substring(at + 1);
    require(
      fields.contains(name) &&
          !values.containsKey(name) &&
          RegExp(r'^[a-zA-Z0-9.,:/_+=@-]+$').hasMatch(value),
      'Unbekannte, doppelte oder ungültige Einstellung in .env.',
    );
    values[name] = value;
  }
  final key = values['FACTORY_N8N_PROJECT'] ?? 'softwarefactory';
  require(
    RegExp(r'^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$').hasMatch(key),
    'Ungültiges Projekt.',
  );
  if (values.containsKey('FACTORY_N8N_SHA256'))
    require(
      validKey(values['FACTORY_N8N_SHA256']!),
      'Ungültiger SHA-256-Wert.',
    );
  if (values.containsKey('FACTORY_N8N_COMMIT'))
    require(
      RegExp(r'^[a-f0-9]{40}$').hasMatch(values['FACTORY_N8N_COMMIT']!),
      'Ungültiger Flutter-Commit.',
    );
  if (values.containsKey('N8N_IMAGE'))
    require(
      RegExp(
        r'^[A-Za-z0-9][A-Za-z0-9._:/-]*(?::[A-Za-z0-9._-]+|@sha256:[a-f0-9]{64})$',
      ).hasMatch(values['N8N_IMAGE']!),
      'n8n benötigt einen Image-Tag oder Digest.',
    );
  return values;
}

Future<void> verifyFiles() async {
  final manifest = regular('SHA256SUMS').readAsLinesSync();
  final hashes = <String, String>{};
  for (final line in manifest) {
    require(
      line.length > 66 && line.substring(64, 66) == '  ',
      'Ungültige Prüfsummenliste.',
    );
    final path = line.substring(66);
    require(
      !path.startsWith('/') &&
          !path.split('/').contains('..') &&
          !hashes.containsKey(path),
      'Unsicherer Pfad.',
    );
    final hash = await sha256.bind(regular(path).openRead()).first;
    require(hash.toString() == line.substring(0, 64), 'Datei verändert: $path');
    hashes[path] = hash.toString();
  }
  require(
    hashes.keys.toSet().containsAll({
      'pi',
      'start.sh',
      'softwarefactory/VERSION',
      for (final name in containerConfiguration) 'softwarefactory/$name',
      'softwarefactory/infrastructure/Dockerfile.dart.dockerignore',
      'softwarefactory/infrastructure/Dockerfile.tools.dockerignore',
      'softwarefactory/.factory/server-arm64/factory-commit.txt',
      'softwarefactory/.factory/server-arm64/web-version.json',
      'softwarefactory/.factory/server-arm64/inputs-arm64.sha256',
      'softwarefactory/apps/factory_dashboard/build/dart-web/version.json',
      'compose.yaml',
      'github.yaml',
      'flutter.yaml',
      'softwarefactory/infrastructure/Dockerfile.dart',
      'softwarefactory/infrastructure/Dockerfile.tools',
      for (final lib in containerLibraries)
        'softwarefactory/.factory/server-arm64/bundle/lib/$lib',
      for (final job in jobs) '$templates/factory-$job.json',
    }),
    'Unvollständiges Pi-Paket.',
  );
  try {
    await _verifyPreparedInputs(hashes);
  } on FormatException {
    throw const PiError('Ungültige ARM64-Dateien oder Webversion.');
  } on FileSystemException {
    throw const PiError(
      'Die ARM64-Paketdateien sind nicht vollständig lesbar.',
    );
  }
}

// SHA256SUMS describes the transfer. Reconstruct the separate build-stage
// receipt so a partial transfer cannot silently drop required runtime files.
Future<void> _verifyPreparedInputs(Map<String, String> hashes) async {
  const root = 'softwarefactory';
  const prepared = '$root/.factory/server-arm64';
  const web = '$root/apps/factory_dashboard/build/dart-web';
  final revision = regular('$prepared/factory-commit.txt').readAsStringSync();
  require(RegExp(r'^[a-f0-9]{40}$').hasMatch(revision), 'Ungültige Revision.');
  final manifest = await webManifest(
    Directory(web),
    revision,
    regular('$root/VERSION').readAsStringSync().trim(),
  );
  final json = jsonEncode(manifest);
  require(
    regular('$prepared/web-version.json').readAsStringSync() == json &&
        (manifest['hashes'] as Map).entries.every(
          (entry) => hashes['$web/${entry.key}'] == entry.value,
        ),
    'Die Webdateien passen nicht zur vorbereiteten Version.',
  );
  final resources = await containerResources(
    Directory(root),
    tracked: {
      for (final path in hashes.keys)
        if (path.startsWith('$root/')) path.substring(root.length + 1),
    },
  );
  final libraries = <String, String>{};
  for (final lib in containerLibraries) {
    final path = '$prepared/bundle/lib/$lib';
    final handle = regular(path).openSync();
    try {
      checkDockerLibrary(handle.readSync(64), 'arm64');
    } finally {
      handle.closeSync();
    }
    libraries[lib] = hashes[path]!;
  }
  require(
    regular('$prepared/inputs-arm64.sha256').readAsStringSync() ==
        containerChecksums(revision, json, libraries, resources),
    'Die Paketdateien passen nicht zur ARM64-Prüfsummenliste.',
  );
}

Map<String, dynamic> prepareWorkflow(
  String job,
  Map<String, dynamic> workflow,
  String id,
  String credential,
) {
  require(
    jobs.contains(job) &&
        workflow['active'] == false &&
        workflow['pinData'] == null,
    'Unzulässiger Workflow.',
  );
  final nodes = workflow['nodes'] as List;
  require(
    nodes.length == 3 &&
        nodes[0]['type'] == 'n8n-nodes-base.manualTrigger' &&
        nodes[1]['type'] == 'n8n-nodes-base.scheduleTrigger' &&
        nodes[2]['type'] == 'n8n-nodes-base.httpRequest' &&
        nodes.every((n) => n['credentials'] == null),
    'Ungültige Workflow-Knoten.',
  );
  final node = nodes.last, params = node['parameters'];
  final health = job == 'health';
  final path = health ? 'health' : 'n8n/$job';
  require(
    params['url'] == 'http://dashboard:8765/api/$path' &&
        params['options']['redirect']['redirect']['followRedirects'] == false &&
        (health
            ? (params['method'] ?? 'GET') == 'GET' &&
                  params['authentication'] == null
            : params['method'] == 'POST' &&
                  params['genericAuthType'] == 'httpHeaderAuth' &&
                  params['authentication'] == 'genericCredentialType'),
    'Ungültige Workflow-Adresse oder Authentifizierung.',
  );
  if (!health)
    node['credentials'] = {
      'httpHeaderAuth': {'id': credential, 'name': 'Factory local'},
    };
  workflow['id'] = id;
  return workflow;
}

void stageImport(Directory dest, String token, Map<String, dynamic> ids) {
  require(validKey(token), 'Ungültiger Automatisierungsschlüssel.');
  final credential = ids['credential'] as String;
  final docs = [
    for (final job in jobs)
      prepareWorkflow(
        job,
        jsonDecode(regular('$templates/factory-$job.json').readAsStringSync()),
        ids[job],
        credential,
      ),
  ];
  final credentials = [
    {
      'id': credential,
      'name': 'Factory local',
      'type': 'httpHeaderAuth',
      'data': {'name': 'X-Factory-Automation', 'value': token},
    },
  ];
  // Only this child of the private, mode-0700 directory is mounted for n8n's UID.
  for (final entry in {'credentials': credentials, 'workflows': docs}.entries) {
    writeAtomic(
      '${dest.path}/${entry.key}.json',
      jsonEncode(entry.value),
      mode: '644',
    );
  }
  permissions(dest.path, '755');
}

bool authenticatedResult(String output) {
  try {
    final start = RegExp(r'^\{', multiLine: true).firstMatch(output);
    if (start == null) return false;
    final run = jsonDecode(output.substring(start.start));
    final result = run['data']['resultData'];
    final step = result['runData']['Local notifications'].single;
    final body = step['data']['main'].single.single['json'];
    return run['finished'] == true &&
        run['status'] == 'success' &&
        result['error'] == null &&
        step['executionStatus'] == 'success' &&
        step['error'] == null &&
        body['job'] == 'notifications' &&
        ['ok', 'review'].contains(body['status']) &&
        body['count'] is int &&
        body['changed'] is bool;
  } catch (_) {
    return false;
  }
}
