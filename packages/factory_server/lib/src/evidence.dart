part of '../factory_server.dart';

const gitChecks = ['commit', 'tree', 'whitespace'];
const stableCandidate = 'c651833cbee97e72416f2fb2eb86e1860306fc33';
const _duties = {
  'Browser': (74, 'Check three browsers on the candidate'),
  'macOS': (93, 'On macOS Install and start'),
  'Windows': (77, 'Setup, restart and test on fresh account'),
  'Raspberry Pi': (77, 'Check ARM64 on real hardware'),
  'Docker': (77, 'AMD64-Container ersetzen'),
  'Warp': (92, 'Detecting the approved run'),
  'Pilot': (92, 'Independent reviews and regressions'),
  'Artifacts': (91, 'Parts list and SHA-256 check'),
  'Rollback': (76, 'Testing for restoration on candidates'),
};

void _evidence(bool condition) {
  if (!condition) throw const FormatException('Check input.');
}

void _sha(Object? value) =>
    _evidence(value is String && RegExp(r'^[a-f0-9]{40}$').hasMatch(value));
String _safeLabel(Object? value) {
  _evidence(
    value is String &&
        RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.+ -]{0,95}$').hasMatch(value),
  );
  return value as String;
}

bool _present(Object? value) =>
    value != null &&
    value != false &&
    value != 0 &&
    value != '' &&
    !(value is List && value.isEmpty) &&
    !(value is Map && value.isEmpty);

RowData evidenceMatrix(String commit, List rows) {
  _sha(commit);
  final selected = rows.where((r) => r[0] == commit).toList();
  final needed = [
    for (final browser in ['chromium', 'firefox', 'webkit'])
      ['browser', 'unknown', browser, 'github'],
    for (final arch in ['amd64', 'arm64'])
      ['docker', arch, 'container', 'github'],
    ['windows', 'amd64', 'portable', 'github'],
    ['pi', 'arm64', 'acceptance', 'hardware'],
  ];
  final pending = <String>[];
  for (final entry in needed) {
    final matches = selected.where(
      (row) => const ListEquality().equals(row.sublist(1, 5), entry),
    );
    if (matches.isEmpty || matches.any((row) => row[5] != 'passed'))
      pending.add(entry.join(' · '));
  }
  return {'commit': commit, 'rows': selected, 'open': pending};
}

RowData stableReport(String commit, RowData checks, num now) {
  _sha(commit);
  final matrix = <RowData>[];
  for (final entry in _duties.entries) {
    final check = checks[entry.key] ?? {};
    final reference = check['reference'];
    final reason = !_present(reference)
        ? 'Detection missing'
        : check['commit'] != commit
        ? 'Other Commit'
        : check['mode'] != 'real'
        ? 'Simulation or unknown origin'
        : now - (check['at'] ?? 0) < 0 || now - (check['at'] ?? 0) >= 7 * 86400
        ? 'Proof of obsolete'
        : check['status'] != 'passed'
        ? 'Not applicable'
        : '';
    matrix.add({
      'key': entry.key,
      'reason': reason,
      'issue': entry.value.$1,
      'next': entry.value.$2,
      'reference': _present(reference) ? _safeLabel(reference) : '–',
    });
  }
  return {
    'commit': commit,
    'checks': checks,
    'open': matrix.where((row) => row['reason'] != '').toList(),
    'matrix': matrix,
  };
}

void nodeHeartbeat(RowData node, RowData data, int now) {
  final clock = data['sentAt'], load = data['loadPercent'];
  if (clock != null) {
    _evidence(clock is int && clock >= 0 && clock < 1000000000000);
    node['clockDelta'] = now - clock;
  }
  if (load != null) {
    _evidence(load is int && load >= 0 && load <= 100);
    node['loadPercent'] = load;
    if (load >= 90) node['overloaded'] = true;
    if (load <= 70) node['overloaded'] = false;
  }
}

List<String> nodeAdmission(RowData node) => [
  if ((node['clockDelta'] ?? 0).abs() > 30)
    'time deviation over 30 s · Checking clocks and connection',
  if (node['overloaded'] == true)
    'Overload · new contracts with a maximum of 70 %',
  if (node['drain'] == true) 'Expiry date · Complete only current contracts',
];
List<String> nodeReasons(RowData node, RowData request, num now) => [
  ...nodeAdmission(node),
  if (node['project'] != request['project'] || node['state'] != 'active')
    'Project release missing or paused',
  if (node['verified'] != true) 'Unchecked information',
  if (now - node['seen'] < 0 || now - node['seen'] >= 300) 'Response outdated',
  if (node['free'] < 1) 'No free space',
  for (final k in ['arch', 'os'])
    if (_present(request[k]) && node[k] != request[k]) '$k does not fit',
  for (final e in (request['sdks'] as Map? ?? {}).entries)
    if (!_present(node['sdks'][e.key]) ||
        _present(e.value) && node['sdks'][e.key] != e.value)
      '${e.key} Missing or deviating',
  if (!(node['actions'] as List).toSet().containsAll(request['actions']))
    'Test action not applicable',
];

RowData nodeCapabilities(RowData raw) {
  _evidence(
    ['Windows', 'Darwin', 'Linux'].contains(raw['os']) &&
        ['amd64', 'arm64'].contains(raw['arch']) &&
        raw['slots'] is int &&
        raw['slots'] >= 1 &&
        raw['slots'] <= 64 &&
        raw['actions'] is List &&
        (raw['actions'] as List).every(gitChecks.contains) &&
        raw['sdks'] is Map &&
        (raw['sdks'] as Map).keys.every(
          ['git', 'dart', 'flutter', 'python'].contains,
        ),
  );
  return {
    ..._projectFields(raw, ['os', 'arch', 'slots']),
    'actions': (raw['actions'] as List).cast<String>().toSet().sorted(),
    'sdks': {
      for (final e in (raw['sdks'] as Map).entries) e.key: _safeLabel(e.value),
    },
  };
}

String evidenceDigest(RowData data, [String? exclude]) =>
    _orderHash({...data}..remove(exclude));
Future<void> verifyArtifact(RowData data, File artifact, String commit) async {
  _sha(commit);
  final native = data['schema'] == 'factory.artifact.v2';
  _evidence(
    (native || data['schema'] == 'factory.artifact.v1') &&
        data['checksum'] == evidenceDigest(data, 'checksum') &&
        data['commit'] == commit &&
        p.basename(artifact.path) == data['file'] &&
        !FileSystemEntity.isLinkSync(artifact.path) &&
        (await sha256.bind(artifact.openRead()).first).toString() ==
            data['sha256'],
  );
  _evidence(
    _present(data['packages']) &&
        _present(data['locks']) &&
        data.containsKey('missing') &&
        !_present(data['missing']),
  );
  final tools = data['tools'];
  _evidence(tools is Map && data['reports'] is List);
  if (native) {
    final version = RegExp(
      r'^[0-9]+\.[0-9]+\.[0-9]+(?:[+-][0-9a-zA-Z.+-]{1,48})?$',
    );
    final locks = data['locks'], packages = data['packages'];
    _evidence(
      data['runtime'] == 'dart' &&
          !tools.containsKey('python') &&
          data['missing'] is List &&
          locks is Map &&
          locks.entries.every(
            (e) =>
                const ['pubspec.lock', 'package-lock.json'].contains(e.key) &&
                e.value is String &&
                RegExp(r'^[a-f0-9]{64}$').hasMatch(e.value),
          ) &&
          packages is List &&
          packages.every(
            (e) =>
                e is Map &&
                e['package'] is String &&
                e['version'] is String &&
                _artifactPackage.hasMatch(e['package']) &&
                _artifactVersion.hasMatch(e['version']) &&
                locks.containsKey(e['lock']),
          ),
    );
    for (final key in [
      'frameworkVersion',
      'dartSdkVersion',
      'dartRuntimeVersion',
    ]) {
      final value = tools[key];
      _evidence(
        value is String && value.length <= 61 && version.hasMatch(value),
      );
    }
  } else {
    for (final key in ['frameworkVersion', 'dartSdkVersion', 'python']) {
      _evidence(_present(tools[key]));
    }
  }
  final steps = <String>{};
  for (final report in data['reports']) {
    _evidence(
      report is Map<String, dynamic> &&
          report['step'] is String &&
          report['commit'] == commit &&
          report['result'] == 'passed' &&
          report['sha256'] == evidenceDigest(report, 'sha256'),
    );
    steps.add(report['step']);
  }
  _evidence(steps.containsAll(['coverage', 'analyze']));
}

String get _platformName => Platform.isWindows
    ? 'Windows'
    : Platform.isMacOS
    ? 'Darwin'
    : 'Linux';
String get _architecture {
  final abi = ffi.Abi.current().toString().split('_').last;
  return switch (abi) {
    'x64' => Platform.isWindows ? 'AMD64' : 'x86_64',
    'arm64' =>
      Platform.isMacOS
          ? 'arm64'
          : Platform.isWindows
          ? 'ARM64'
          : 'aarch64',
    _ => abi,
  };
}

Future<RowData> captureEnvironment(
  Directory folder, {
  bool reference = false,
}) async {
  final versions = <String, String>{};
  Future<void> readVersion(String tool, String? path, String pattern) async {
    if (path == null) return;
    try {
      final process = await Process.start(path, ['--version']);
      try {
        final result = await Future.wait<dynamic>([
          process.exitCode,
          process.stdout.transform(utf8.decoder).join(),
          process.stderr.drain<void>(),
        ]).timeout(const Duration(seconds: 3));
        final match = RegExp(pattern).firstMatch(result[1]);
        if (result.first == 0 && match != null) versions[tool] = match[1]!;
      } finally {
        process.kill();
      }
    } on Exception {
      /* An unavailable tool is omitted from the profile. */
    }
  }

  // Probe the old interpreter only during explicit compatibility comparisons.
  if (reference)
    await readVersion(
      'python',
      _tool(Platform.isWindows ? 'python.exe' : 'python3'),
      r'^Python ([0-9.]+)',
    );
  final flutter = _tool(Platform.isWindows ? 'flutter.bat' : 'flutter');
  if (flutter != null) {
    try {
      final info = jsonDecode(
        File(p.join(p.dirname(flutter), 'cache', 'flutter.version.json'))
            .readAsStringSync(),
      );
      for (final key in ['frameworkVersion', 'dartSdkVersion']) {
        if (info[key] is String &&
            RegExp(r'^[0-9][0-9a-zA-Z.+-]{0,60}$').hasMatch(info[key]))
          versions[key] = info[key];
      }
    } on Exception {
      /* SDK metadata optional. */
    }
  }
  // A standalone SDK can be available on runners without Flutter. The
  // runtime bundled with a compiled Factory binary is not evidence of one.
  if (!reference && !versions.containsKey('dartSdkVersion')) {
    await readVersion(
      'dartSdkVersion',
      _tool(Platform.isWindows ? 'dart.exe' : 'dart'),
      r'^Dart SDK version: ([0-9][0-9a-zA-Z.+-]{0,60})(?:\s|$)',
    );
  }
  await readVersion(
    'git',
    _tool(Platform.isWindows ? 'git.exe' : 'git'),
    r'^git version ([0-9.]+)',
  );
  final locks = <String, String>{};
  for (final name in [
    'pubspec.lock',
    'package-lock.json',
    'yarn.lock',
    'pnpm-lock.yaml',
    'poetry.lock',
  ]) {
    final file = File(p.join(folder.path, name));
    if (!FileSystemEntity.isLinkSync(file.path) &&
        file.existsSync() &&
        file.lengthSync() <= 8000000)
      locks[name] = sha256.convert(file.readAsBytesSync()).toString();
  }
  final data = {
    'schema': 'factory.environment.v1',
    'os': _platformName,
    'arch': _architecture,
    'tools': versions,
    'locks': locks,
  };
  return {...data, 'sha256': evidenceDigest(data)};
}

Future<bool> gitCheck(Directory root, String head, String step) async {
  _sha(head);
  _evidence(gitChecks.contains(step));
  try {
    if (step == 'whitespace') {
      await _inspectGit(root, [
        'diff-tree',
        '--no-ext-diff',
        '--no-textconv',
        '--check',
        '--root',
        '-r',
        head,
      ]);
      return true;
    }
    final result = await _inspectGit(root, [
      'rev-parse',
      '--verify',
      '$head^{$step}',
    ]);
    return step == 'commit' ? result == head : result.isNotEmpty;
  } catch (_) {
    return false;
  }
}

Future<RowData> reproduce(
  RowData data,
  Directory dir, {
  String? step,
  bool corrected = false,
}) async {
  _evidence(
    data['schema'] == 'factory.reproduction.v1' &&
        gitChecks.contains(data['step']),
  );
  _sha(data['commit']);
  _evidence(
    data['checksum'] == evidenceDigest(data, 'checksum') &&
        data['profile']['sha256'] == evidenceDigest(data['profile'], 'sha256'),
  );
  final local = await captureEnvironment(
    dir,
    reference:
        Platform.environment['FACTORY_REFERENCE_TEST'] == '1' &&
        data['profile']['tools'] is Map &&
        data['profile']['tools'].containsKey('python'),
  );
  final head = await _inspectGit(dir, [
    'rev-parse',
    '--verify',
    'HEAD^{commit}',
  ]);
  _evidence(
    local['tools']['git'] != null && (corrected || head == data['commit']),
  );
  final result = <String, dynamic>{
    'origin': data['checksum'],
    'commit': head,
    'profile': local['sha256'],
    'environment': const DeepCollectionEquality().equals(local, data['profile'])
        ? 'same'
        : 'different',
    'state': 'preview',
  };
  if (step != null) {
    _evidence(step == data['step']);
    final passed = await gitCheck(dir, head, step);
    result.addAll({
      'state': passed ? 'passed' : 'failed',
      'error': passed ? null : 'git-$step',
    });
  }
  return result;
}

Future<int> evidenceCommand(List<String> args) async {
  RowData read() => jsonDecode(File(args[1]).readAsStringSync()) as RowData;
  void show(Object value) =>
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(value));
  final now = DateTime.now().microsecondsSinceEpoch / 1000000;
  try {
    switch (args.first) {
      case 'matrix':
        final data = read();
        show(evidenceMatrix(data['commit'], data['rows']));
      case 'nodes':
        final data = read();
        show({
          for (final row in data['nodes'])
            row['id']: nodeReasons(row, data['request'], now),
        });
      case 'stable':
        final data = args.length == 1
            ? {'commit': stableCandidate, 'checks': <String, dynamic>{}}
            : read();
        _evidence(data['commit'] == stableCandidate);
        final result = stableReport(stableCandidate, data['checks'], now);
        show(result);
        return result['open'].isEmpty ? 0 : 2;
      case 'proof':
        await verifyArtifact(read(), File(args[2]), args[3]);
        stdout.writeln('OK');
      case 'environment':
        final folder = Directory(args[1]);
        _evidence(folder.existsSync());
        show(await captureEnvironment(folder));
      case 'reproduce':
        final options =
            (ArgParser()
                  ..addOption('run', allowed: gitChecks)
                  ..addFlag('corrected', negatable: false))
                .parse(args.skip(3));
        _evidence(options.rest.isEmpty && File(args[1]).lengthSync() <= 65536);
        show(
          await reproduce(
            read(),
            Directory(args[2]),
            step: options['run'],
            corrected: options['corrected'],
          ),
        );
      default:
        throw const FormatException();
    }
    return 0;
  } catch (_) {
    stderr.writeln(switch (args.first) {
      'proof' => 'Evidence or file incomplete, reversed or modified.',
      'reproduce' => 'Check the package, git or checkout.',
      'environment' => 'Project folder missing',
      'stable' => 'Other candidate',
      _ => 'Check input.',
    });
    return ['matrix', 'nodes'].contains(args.first) ? 1 : 2;
  }
}
