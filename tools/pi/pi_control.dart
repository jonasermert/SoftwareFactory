import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart' show decodeUniqueJson;
import 'package:yaml/yaml.dart';

import 'pi_backup.dart';
import 'pi_config.dart';

const usage = '''SoftwareFactory · Raspberry Pi 64 Bit
  ./pi start       Neue Installation oder vorhandenes Paket starten
  ./pi adopt       Gestoppte bestehende Volumes sichern und übernehmen
  ./pi connect     Vorlagen bei einer Übernahme einmalig hinzufügen
  ./pi prepare     Abhängigkeiten der netzwerkfähigen Flutter-Umgebung laden
  ./pi admin       Erstes Dashboard-Konto anlegen
  ./pi status      Dienste und HTTP-Bereitschaft prüfen
  ./pi stop        Beide Dienste ohne Datenverlust stoppen
  ./pi backup      Gestoppte Datenvolumes und lokale Konfiguration sichern
  ./pi verify      Paketdateien ohne Docker prüfen
  ./pi verify-backup ORDNER   Übertragene Sicherung ohne Docker prüfen''';

typedef Docker = Future<String> Function(
  List<String> args,
  Map<String, String> env,
);

const _provisioning = {'credentials', 'workflow', 'probe'};

Map<String, dynamic> _readState(File file) {
  const phases = {'setup', 'existing', 'connected', ..._provisioning};
  const invalid = PiError('Ungültige .pi/state.json. Sicherung prüfen.');
  if (file.lengthSync() > 8192) throw invalid;
  final Object? data;
  try {
    data = decodeUniqueJson(file.readAsStringSync());
  } on FormatException {
    throw invalid;
  }
  if (data is! Map<String, dynamic> ||
      !phases.contains(data['phase']) ||
      data['reuse'] is! bool ||
      data['ids'] is! Map) {
    throw invalid;
  }
  final ids = data['ids'] as Map;
  final values = <String>{};
  final id = RegExp(r'^[a-f0-9]{16}$');
  for (final name in ['credential', ...jobs]) {
    final value = ids[name];
    if (value is! String || !id.hasMatch(value) || !values.add(value)) {
      throw invalid;
    }
  }
  return data;
}

Map<String, String> dockerEnv(Map<String, String> env) => {
  for (final k in ['PATH', 'HOME', 'USER', 'XDG_RUNTIME_DIR', 'DOCKER_CONFIG'])
    if (Platform.environment[k] != null) k: Platform.environment[k]!,
  ...env,
};

Future<String> dockerCli(List<String> args, Map<String, String> env) async {
  final interactive = args.contains('init-admin');
  final result = await Process.start(
    'docker',
    args,
    environment: dockerEnv(env),
    includeParentEnvironment: false,
    mode: interactive ? ProcessStartMode.inheritStdio : ProcessStartMode.normal,
  );
  if (interactive) {
    require(
      await result.exitCode == 0,
      'Konto nicht angelegt. Bestehende Konten bleiben erhalten.',
    );
    return '';
  }
  await result.stdin.close();
  final text = result.stdout
      .transform(const Utf8Decoder(allowMalformed: true))
      .join();
  final errors = result.stderr.drain<void>();
  final code = await result.exitCode;
  await errors;
  final out = await text;
  require(
    code == 0,
    'Docker-Vorgang fehlgeschlagen (${args.first}). Docker, Images, Speicher und Protokolle prüfen.',
  );
  return out.trim();
}

Future<bool> ready(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  client.findProxy = (_) => 'DIRECT';
  try {
    final req = await client.getUrl(uri);
    req.followRedirects = false;
    final res = await req.close().timeout(const Duration(seconds: 6));
    final body = await res
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 6));
    return res.statusCode == 200 &&
        (uri.port == 5678 || jsonDecode(body)['status'] == 'ok');
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

Future<void> readiness() async {
  final end = DateTime.now().add(const Duration(minutes: 5));
  do {
    if (await ready(Uri.parse('http://127.0.0.1:8765/api/health')) &&
        await ready(Uri.parse('http://127.0.0.1:5678/healthz/readiness')))
      return;
    await Future<void>.delayed(const Duration(seconds: 3));
  } while (DateTime.now().isBefore(end));
  throw const PiError(
    'Dienste nicht bereit. ./pi status und Docker-Protokolle prüfen.',
  );
}

Future<void> archiveVolume(String name, Directory folder) async {
  final file = File('${folder.path}/$name.tar.gz');
  final child = await Process.start(
    'docker',
    [
      'run',
      '--rm',
      '--network',
      'none',
      '--read-only',
      '--cap-drop',
      'ALL',
      '--security-opt',
      'no-new-privileges:true',
      '--user',
      name == boardVolume ? '10001:10001' : '1000:1000',
      '--mount',
      'type=volume,source=$name,target=/source,readonly',
      'busybox:1.37.0',
      'tar',
      'czf',
      '-',
      '-C',
      '/source',
      '.',
    ],
    environment: dockerEnv({}),
    includeParentEnvironment: false,
  );
  final errors = child.stderr.drain<void>();
  try {
    await child.stdin.close();
    await child.stdout.pipe(file.openWrite());
    require(
      await child.exitCode == 0 && file.lengthSync() > 0,
      'Sicherung fehlgeschlagen: $name',
    );
    await errors;
    require(
      (await Process.run('tar', ['-tzf', file.path])).exitCode == 0,
      'Archivprüfung fehlgeschlagen: $name',
    );
  } finally {
    child.kill();
  }
}

class PiStack {
  PiStack({
    this.docker = dockerCli,
    this.check = readiness,
    this.archive = archiveVolume,
  });
  final Docker docker;
  final Future<void> Function() check;
  final Future<void> Function(String, Directory) archive;
  final env = <String, String>{};
  final overlays = <String>[];
  late Map<String, dynamic> state;
  static const stateFile = '.pi/state.json';
  Future<String> call(List<String> args) => docker(args, env);
  Future<String> compose(List<String> args) => call([
    'compose',
    '--env-file',
    '/dev/null',
    '-p',
    'softwarefactory-pi',
    '-f',
    'compose.yaml',
    for (final file in overlays) ...['-f', file],
    ...args,
  ]);
  void save(String phase) {
    state['phase'] = phase;
    writeAtomic(stateFile, jsonEncode(state));
  }

  Future<Set<String>> existing() async =>
      (await call(['volume', 'ls', '--format', '{{.Name}}']))
          .split('\n')
          .toSet()
          .intersection({boardVolume, automationVolume});
  Future<void> exclusive(
    Iterable<String> volumes, {
    bool allowOwn = false,
  }) async {
    for (final v in volumes) {
      final entries = await call([
        'ps',
        '--filter',
        'volume=$v',
        '--format',
        '{{.Label "com.docker.compose.project"}} {{.Label "com.docker.compose.project.working_dir"}}',
      ]);
      for (final line in const LineSplitter().convert(entries)) {
        require(
          allowOwn && line == 'softwarefactory-pi ${Directory.current.path}',
          'Volume $v ist belegt. Zuerst den früheren Stack stoppen.',
        );
      }
    }
  }

  Future<void> backup(Set<String> volumes) async {
    require(volumes.isNotEmpty, 'Keine vorhandenen Volumes.');
    await exclusive(volumes);
    directory('backups', private: true);
    final name =
        'backups/${DateTime.now().toUtc().toIso8601String().replaceAll(':', '-')}-${randomHex(6)}';
    final pending = Directory('$name.partial')..createSync();
    permissions(pending.path, '700');
    final files = <String>{};
    for (final v in volumes) {
      await exclusive(volumes);
      await archive(v, pending);
      files.add('$v.tar.gz');
    }
    for (final path in ['.env', 'factory-token.txt', stateFile]) {
      if (!absent(path)) {
        final file = path.split('/').last;
        regular(path).copySync('${pending.path}/$file');
        files.add(file);
      }
    }
    await sealPiBackup(pending, files);
    await exclusive(volumes);
    pending.renameSync(name);
    stdout.writeln('Private Sicherung: $name');
  }

  void configure({required bool create}) {
    final raw = absent('.env') ? '' : regular('.env').readAsStringSync();
    env.addAll(configuration(raw));
    env.putIfAbsent('FACTORY_N8N_PROJECT', () => 'softwarefactory');
    final key = env['FACTORY_N8N_PROJECT']!;
    final projects = loadYaml(
      regular('softwarefactory/config/projects.yaml').readAsStringSync(),
    ) as Map;
    require(
      projects.containsKey(key),
      'Unbekanntes Projekt. config/projects.yaml prüfen.',
    );
    const secret = 'factory-token.txt';
    const sha = 'FACTORY_N8N_SHA256';
    if (absent(secret) && env[sha] == null && create) {
      writeAtomic(secret, '${randomHex(64)}\n');
    }
    if (!absent(secret)) {
      final token = regular(secret).readAsStringSync().trim();
      permissions(secret, '600');
      require(
        validKey(token) && (env[sha] == null || digest(token) == env[sha]),
        'Token passt nicht zur .env. Sicherung prüfen.',
      );
      if (env[sha] == null && create) {
        env[sha] = digest(token);
        writeAtomic(
          '.env',
          '${raw.isEmpty ? "FACTORY_N8N_PROJECT=$key" : raw.trimRight()}\nFACTORY_N8N_SHA256=${env[sha]}\n',
        );
      }
    }
    require(
      env[sha] != null,
      'Automatisierungsschlüssel fehlt. Lokale .env und Token wiederherstellen.',
    );
    permissions('.env', '600');
    if (env.containsKey('FACTORY_N8N_COMMIT')) {
      require(
        projects[key]['type'].toString().startsWith('flutter-'),
        'Flutter-Modus benötigt ein registriertes Flutter-Projekt.',
      );
      regular('runner/flutter/bin/flutter');
      regular('runner/project/pubspec.lock');
      regular('runner/project/pubspec.yaml');
      require(!absent('runner/project/.git'), 'Git-Arbeitskopie fehlt.');
      writeAtomic(
        '.pi/checkouts.json',
        jsonEncode({key: '/opt/runner/project'}),
        mode: '644',
      );
      overlays.add('flutter.yaml');
    }
    if (!absent('github-token.txt')) {
      require(
        overlays.isEmpty,
        'GitHub-Schlüssel und ausführbarer Flutter-Code benötigen getrennte Profile.',
      );
      final token = regular('github-token.txt').readAsStringSync().trim();
      require(
        RegExp(r'^[!-~]{1,8192}$').hasMatch(token),
        'Ungültige GitHub-Zugangsdaten.',
      );
      permissions('github-token.txt', '600');
      writeAtomic('.pi/github-token', token, mode: '644');
      overlays.add('github.yaml');
    } else if (!absent('.pi/github-token')) {
      regular('.pi/github-token').deleteSync();
    }
    directory('reports');
  }

  Future<void> provision() async {
    final ids = state['ids'] as Map<String, dynamic>;
    final tmp = Directory('.pi').createTempSync('import-');
    try {
      stageImport(
        tmp,
        regular('factory-token.txt').readAsStringSync().trim(),
        ids,
      );
      for (final name in ['credentials', 'workflow']) {
        if (state['phase'] != name) continue;
        stdout.writeln('n8n importiert $name …');
        final out = await compose([
          'run',
          '--rm',
          '--no-deps',
          '-T',
          '-v',
          '${tmp.absolute.path}:/bootstrap:ro',
          'n8n',
          'import:$name',
          '--input=/bootstrap/${name == 'workflow' ? 'workflows' : name}.json',
        ]);
        require(
          out.contains(
            name == 'workflow'
                ? 'Successfully imported 8 workflows'
                : 'Successfully imported 1 credential.',
          ),
          'n8n-Import unbestätigt: $name',
        );
        save(name == 'credentials' ? 'workflow' : 'probe');
      }
    } finally {
      tmp.deleteSync(recursive: true);
    }
    if (state['phase'] == 'probe') {
      stdout.writeln('Prüfe authentifizierte Verbindung aus n8n …');
      final out = await compose([
        'run',
        '--rm',
        '--no-deps',
        '-T',
        'n8n',
        'execute',
        '--id=${ids['notifications']}',
        '--rawOutput',
      ]);
      require(
        authenticatedResult(out),
        'Kein gültiges Ergebnis vom Benachrichtigungs-Workflow.',
      );
      save('connected');
    }
  }

  Future<void> run(String op) async {
    if (op == 'verify') {
      await verifyFiles();
      stdout.writeln('Prüfsummen stimmen.');
      return;
    }
    require(
      [
        'start',
        'adopt',
        'connect',
        'admin',
        'prepare',
        'status',
        'backup',
        'stop',
      ].contains(op),
      usage,
    );
    require(
      [
        'aarch64',
        'arm64',
      ].contains(await call(['info', '--format', '{{.Architecture}}'])),
      'Docker-Host mit ARM64 erforderlich.',
    );
    require(
      (await call([
        'context',
        'inspect',
        '--format',
        '{{.Endpoints.docker.Host}}',
      ])).startsWith('unix://'),
      'Lokalen Docker-Kontext auswählen.',
    );
    await call(['compose', 'version']);
    final volumes = await existing();
    if (op == 'backup') {
      await backup(volumes);
      return;
    }
    final first = absent(stateFile);
    if (op == 'stop' && !first) {
      // The previous package can be stopped before repairing a damaged receipt.
      regular(stateFile);
      env['FACTORY_N8N_SHA256'] = '0' * 64;
      await exclusive(volumes, allowOwn: true);
      await compose(['stop']);
      return;
    }
    if (first) {
      require(
        op == 'start' || op == 'adopt',
        'Zuerst ./pi start oder ./pi adopt aufrufen.',
      );
      require(
        op == 'adopt' ? volumes.isNotEmpty : volumes.isEmpty,
        volumes.isEmpty ? 'Keine alten Volumes. ./pi start verwenden.' : 'Bestehende Daten erkannt. Nach dem Stoppen des alten Stacks ./pi adopt verwenden.',
      );
      if (op == 'adopt') {
        if (volumes.contains(boardVolume)) {
          require(
            !absent('factory-token.txt') ||
                (!absent('.env') &&
                    configuration(regular('.env').readAsStringSync())
                        .containsKey('FACTORY_N8N_SHA256')),
            'Für das bestehende Dashboard zuerst .env oder factory-token.txt übernehmen.',
          );
        }
        await backup(volumes);
      }
      state = {
        'phase': 'setup',
        'reuse': volumes.contains(automationVolume),
        'ids': {
          for (final job in ['credential', ...jobs]) job: randomHex(16),
        },
      };
    } else {
      state = _readState(regular(stateFile));
      require(op != 'adopt', 'Bereits eingerichtet. ./pi start verwenden.');
      require(
        state['phase'] == 'setup' || volumes.length == 2,
        'Ein registriertes Volume fehlt. Sicherung prüfen.',
      );
    }
    final connect = op == 'connect';
    if (connect) {
      require(
        state['phase'] == 'existing',
        'Vorlagen wurden bereits eingerichtet.',
      );
      require(
        !absent('factory-token.txt'),
        'Für den Import wird der bisherige factory-token.txt benötigt.',
      );
      await backup(volumes);
    }
    final busy = _provisioning.contains(state['phase']);
    await exclusive(volumes, allowOwn: !first && !connect);
    if (busy) await exclusive([automationVolume]);
    configure(create: first);
    if (first && op == 'start')
      require(
        !absent('factory-token.txt'),
        'Bei einer Neuinstallation vorhandenen Token ergänzen oder die .env ohne Digest anlegen.',
      );
    await compose(['config', '--quiet']);
    if (op == 'status') {
      stdout.writeln(await compose(['ps']));
      final up = (await compose(['ps', '--services', '--status', 'running']))
          .split('\n');
      require(
        up.contains('dashboard') && up.contains('n8n'),
        'Mindestens ein Dienst ist gestoppt.',
      );
      await check();
      return;
    }
    if (op == 'prepare') {
      require(
        overlays.contains('flutter.yaml'),
        'Zuerst Flutter-Verzeichnis und Commit einrichten.',
      );
      await exclusive(volumes);
      await compose(['build', 'dashboard']);
      final image = await compose(['config', '--images', 'dashboard']);
      require(
        RegExp(r'^softwarefactory-tools:arm64-[0-9a-f]+$').hasMatch(image),
        'Unerwartetes Flutter-Image.',
      );
      await call([
        'run',
        '--rm',
        '--read-only',
        '--cap-drop',
        'ALL',
        '--security-opt',
        'no-new-privileges:true',
        '--mount',
        'type=bind,source=${Directory.current.path}/runner,target=/opt/runner',
        '--tmpfs',
        '/tmp:rw,nosuid,nodev,size=768m,mode=1777',
        '-e',
        'FLUTTER_ROOT=/opt/runner/flutter',
        '-e',
        'HOME=/opt/runner/home',
        '-e',
        'PUB_CACHE=/opt/runner/pub-cache',
        '-e',
        'CI=true',
        '-e',
        'FLUTTER_SUPPRESS_ANALYTICS=true',
        '--entrypoint',
        '/opt/runner/flutter/bin/flutter',
        '-w',
        '/opt/runner/project',
        image,
        'pub',
        'get',
        '--enforce-lockfile',
      ]);
      stdout.writeln('Flutter-Abhängigkeiten geladen.');
      return;
    }
    if (op == 'admin') {
      await compose([
        'exec',
        'dashboard',
        '/app/bin/factory_server',
        'access',
        'init-admin',
        'admin',
      ]);
      return;
    }
    if (first) save('setup');
    if (state['phase'] == 'setup') {
      for (final v in {boardVolume, automationVolume}.difference(volumes)) {
        require(
          await call(['volume', 'create', v]) == v,
          'Volume konnte nicht angelegt werden.',
        );
      }
      save(
        state['reuse'] == true || absent('factory-token.txt')
            ? 'existing'
            : 'credentials',
      );
    }
    if (connect) save('credentials');
    stdout.writeln('Starte Dashboard …');
    await compose([
      'up',
      '--build',
      if (overlays.isNotEmpty) '--force-recreate',
      '-d',
      '--wait',
      '--wait-timeout',
      '360',
      'dashboard',
    ]);
    if (_provisioning.contains(state['phase'])) await provision();
    await compose(['up', '--no-deps', '-d', 'n8n']);
    await check();
    stdout.writeln(
      'Dashboard und n8n sind bereit. SSH-Tunnel siehe README.md.',
    );
    if (state['phase'] == 'existing')
      stdout.writeln(
        'Vorhandene n8n-Installation unverändert übernommen. Vorlagen bei Bedarf mit ./pi connect ergänzen.',
      );
  }
}

Future<void> main(List<String> args) async {
  if (args.firstOrNull == 'verify-backup') {
    if (args.length != 2) {
      stderr.writeln('Aufruf: ./pi verify-backup ORDNER');
      exitCode = 64;
      return;
    }
    try {
      await verifyPiBackup(Directory(args.last));
      stdout.writeln('Sicherungsdateien stimmen.');
    } on PiError catch (error) {
      stderr.writeln(error);
      exitCode = 1;
    } on FileSystemException {
      stderr.writeln('Sicherungsdateien nicht lesbar.');
      exitCode = 1;
    }
    return;
  }
  if (args.length > 1 || args.firstOrNull == '--help') {
    stdout.writeln(usage);
    if (args.length > 1) exitCode = 64;
    return;
  }
  final op = args.firstOrNull ?? 'start';
  RandomAccessFile? lock;
  try {
    if (Platform.resolvedExecutable.endsWith('/pi'))
      Directory.current = File(Platform.resolvedExecutable).parent;
    directory('.pi', private: true);
    if (!absent('.pi/lock')) regular('.pi/lock');
    lock = File('.pi/lock').openSync(mode: FileMode.append)
      ..lockSync(FileLock.exclusive);
    if (['start', 'adopt', 'connect', 'prepare', 'admin'].contains(op))
      await verifyFiles();
    await PiStack().run(op);
  } on PiError catch (e) {
    stderr.writeln(e);
    exitCode = 1;
  } catch (_) {
    stderr.writeln(
      'Start fehlgeschlagen. Pi-Paket, Docker-Zugriff, Dateirechte und laufende Prozesse prüfen.',
    );
    exitCode = 1;
  } finally {
    lock?.closeSync();
  }
}
