part of '../../factory_server.dart';

const referenceSchema = 'reference-preflight/1';

RowData _referenceSdk(Directory sdk) {
  final bin = p.join(sdk.path, 'bin'), cache = p.join(bin, 'cache');
  RowData version = {};
  try {
    version = _referenceJson(File(p.join(cache, 'flutter.version.json')));
  } catch (_) {
    /* Missing fields become explicit blockers. */
  }
  String? value(String key, String path) {
    final v = version[key];
    return v is String &&
            RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+[a-zA-Z0-9.+-]{0,80}$')
                .hasMatch(v) &&
            File(path).existsSync()
        ? v
        : null;
  }

  return {
    'flutter': value(
      'frameworkVersion',
      p.join(bin, Platform.isWindows ? 'flutter.bat' : 'flutter'),
    ),
    'dart': value(
      'dartSdkVersion',
      p.join(
        cache,
        'dart-sdk',
        'bin',
        Platform.isWindows ? 'dart.exe' : 'dart',
      ),
    ),
  };
}

String referenceFixture(RowData item) {
  final text = _reportLine([
    for (final key in ['dataset', 'fixture', 'approval']) item[key],
  ]);
  final ascii = StringBuffer();
  for (final unit in text.codeUnits) {
    if (unit >= 127) {
      ascii.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
    } else {
      ascii.writeCharCode(unit);
    }
  }
  return sha256.convert(utf8.encode(ascii.toString())).toString();
}

Future<List<String>> _sourceBlockers(
  Directory factory,
  String role,
  Directory root,
  RowData row,
) async {
  if (!root.existsSync()) return ['Folders missing'];
  try {
    if (role == 'package') {
      _verifyArchive(File(p.join(root.path, _referenceFile)));
    } else if (role == 'app') {
      return ((await _verifyReference(factory, root, row))['blockers'] as List)
          .cast<String>();
    } else {
      await verifyReferenceTree(root, role, row['commit']);
    }
  } catch (_) {
    return ['Source missing or deviating'];
  }
  return [];
}

RowData _pins(Directory factory) => _referenceJson(
  File(p.join(factory.path, 'config', 'reference-projects.json')),
);

Future<RowData> captureReferences(
  Directory factory,
  String host,
  Map<String, Directory> roots,
  Directory sdk,
  RowData plan,
) async {
  _evidence(RegExp(r'^[a-zA-Z0-9_-]{1,32}$').hasMatch(host));
  final gaps = referenceGaps(plan),
      versions = _referenceSdk(sdk),
      rows = <String, RowData>{};
  for (final e in _pins(factory).entries) {
    final role = e.key, row = e.value as RowData;
    _evidence(['project', 'commit'].every((k) => plan[role][k] == row[k]));
    final timer = Stopwatch()..start();
    final blockers = await _sourceBlockers(factory, role, roots[role]!, row);
    timer.stop();
    final tools = {
      for (final key in ['dart', if (role != 'package') 'flutter'])
        key: versions[key],
    };
    for (final e in tools.entries) {
      if (e.value == null) blockers.add('${e.key} missing');
    }
    if (role == 'windows' && !Platform.isWindows)
      blockers.add('Windows missing');
    rows[role] = {
      'project': row['project'],
      'source': row['commit'] ?? _referenceDigest,
      'fixture': referenceFixture(plan[role]),
      'sdk': tools,
      'elapsed_us': timer.elapsedMicroseconds,
      'blockers': blockers,
    };
  }
  final os = Platform.isWindows
      ? 'Windows'
      : Platform.isMacOS
      ? 'Darwin'
      : 'Linux';
  String uname(String arg) {
    final r = Process.runSync('/usr/bin/uname', [arg]);
    _evidence(r.exitCode == 0);
    return r.stdout.toString().trim();
  }

  return {
    'schema': referenceSchema,
    'host': host,
    'os': os,
    'version': Platform.isWindows
        ? Platform.operatingSystemVersion
        : uname('-r'),
    'arch': Platform.isWindows
        ? Platform.environment['PROCESSOR_ARCHITEW6432'] ??
              Platform.environment['PROCESSOR_ARCHITECTURE'] ??
              ffi.Abi.current().toString()
        : uname('-m'),
    'python': null,
    'dart': Platform.version.split(' ').first,
    'timestamp': DateTime.now().toUtc().toIso8601String().replaceFirst(
      'Z',
      '+00:00',
    ),
    'gaps': gaps,
    'rows': rows,
  };
}

RowData compareReferences(RowData old, RowData current, RowData plan) {
  _evidence(
    old['schema'] == referenceSchema &&
        reports.differentPeople(old['host'], current['host']) &&
        _keys(old['rows'], _roles.toSet()),
  );
  final rows = <String, RowData>{};
  for (final role in _roles) {
    final a = old['rows'][role] as RowData,
        b = current['rows'][role] as RowData;
    _evidence(
      _keys(a, b.keys.toSet()) &&
          a['elapsed_us'] is int &&
          a['elapsed_us'] >= 0 &&
          a['blockers'] is List,
    );
    rows[role] = {
      'changed': [
        for (final field in ['project', 'source', 'fixture', 'sdk', 'blockers'])
          if (!const DeepCollectionEquality().equals(a[field], b[field])) field,
      ],
      'baseline_blocked': a['blockers'].isNotEmpty,
      'delta_us': b['elapsed_us'] - a['elapsed_us'],
      'owner': plan[role]['owner'],
    };
  }
  return {
    'environment': [
      for (final k in [
        'os',
        'version',
        'arch',
        'python',
        if (old.containsKey('dart')) 'dart',
      ])
        if (old[k] != current[k]) k,
    ],
    'rows': rows,
    'baseline_gaps': old['gaps'] is! List || old['gaps'].isNotEmpty,
  };
}

RowData assessReferences(RowData report) {
  _evidence(_keys(report, {'hosts', 'setup', 'terminal', 'builds'}));
  final hosts = report['hosts'] as List,
      setup = report['setup'] as List,
      terminal = report['terminal'] as RowData,
      builds = report['builds'] as List;
  final [a, b] = hosts;
  bool same(Object? x, Object? y) =>
      const DeepCollectionEquality().equals(x, y);
  final gaps = <String>[];
  if (!reports.differentPeople(a['host'], b['host']))
    gaps.add('Hosts not separate');
  for (final host in hosts) {
    if (host['schema'] != referenceSchema ||
        !same(host['gaps'], []) ||
        !_keys(host['rows'], _roles.toSet()))
      gaps.add('Reference plan incomplete');
  }
  for (final role in _roles) {
    final x = a['rows'][role], y = b['rows'][role];
    if ([
          'project',
          'source',
          'fixture',
          'sdk',
        ].any((k) => !same(x[k], y[k]) || !reports.populated(x[k])) ||
        !(x['sdk'] as Map).values.every(reports.populated) ||
        !same(x['blockers'], []) ||
        !same(y['blockers'], []))
      gaps.add('Derogation · $role');
  }
  if (!same(setup.map((s) => s['host']).toSet(), {'server', 'windows'}))
    gaps.add('Establishment report missing');
  for (final s in setup) {
    final checks = s['checks'] as List;
    if (s['schema'] != 'softwarefactory.setup.v1' ||
        !checks.map((r) => r['id']).toSet().containsAll([
          'profile',
          'board',
          'reports',
        ]) ||
        [...checks, ...?s['browser']].any((r) => r['state'] != 'ok'))
      gaps.add('Checking the equipment');
  }
  if (!_keys(terminal, {'cli', 'web', 'windows'})) {
    gaps.add('CLI comparison incomplete');
  } else {
    final first = terminal['cli'];
    if (first['schema'] != cliSchema ||
        first['code'] != 0 ||
        terminal.values.any(
          (row) => [
            'project',
            'arguments',
            'effect',
            'code',
            'schema',
            'hint',
          ].any((k) => !row.containsKey(k) || !same(row[k], first[k])),
        ))
      gaps.add('CLI-Diagnose different');
  }
  if (builds.length != 2 ||
      builds.map((b) => b['sdk']['flutter']).toSet().length != 2 ||
      builds.any(
        (r) => r['step'] != 'build' || r['code'] is! int || r['code'] != 0,
      ))
    gaps.add('Two different successful builds required');
  return {'blockers': gaps, 'release': null};
}

Future<(int, String?)> referenceCommand(
  Directory factory,
  Directory cwd,
  List<String> args,
) async {
  _evidence(args.isNotEmpty);
  File file(String path) => File(p.normalize(p.join(cwd.path, path)));
  Directory folder(String path) => Directory(file(path).absolute.path);
  (int, String) result(bool blocked, RowData value) =>
      (blocked ? 1 : 0, _prettyJSON.convert(value));
  switch (args.first) {
    case 'check':
      _evidence(args.length == 2);
      final report = assessReferences(
        decodeUniqueJson(file(args.last).readAsStringSync()),
      );
      return result(report['blockers'].isNotEmpty, report);
    case 'sources':
      final opts = (ArgParser()..addFlag('offline', negatable: false)).parse(
        args.skip(1),
      );
      await mirrorReference(
        folder(opts.rest.single),
        offline: opts.flag('offline'),
      );
      return (0, '$_referenceFile $_referenceDigest');
    case 'plan':
      final opts =
          (ArgParser()
                ..addOption('plan')
                ..addOption('app')
                ..addOption('member'))
              .parse(args.skip(1));
      final plan = opts.option('plan'),
          app = opts.option('app'),
          member = opts.option('member');
      _evidence(
        opts.rest.isEmpty && (member == null || app != null && plan == null),
      );
      if (app != null && plan == null)
        return result(
          false,
          await inspectReferenceApp(folder(app), member ?? '.'),
        );
      final raw = plan == null
          ? _pins(factory)
          : decodeUniqueJson(file(plan).readAsStringSync()) as RowData;
      final gaps = referenceGaps(raw);
      final checked = app == null
          ? null
          : await _verifyReference(factory, folder(app), raw['app']);
      return result(
        gaps.isNotEmpty || checked == null || checked['blockers'].isNotEmpty,
        {'gaps': gaps, 'app': checked, 'release': null},
      );
    case 'capture':
      final parser = ArgParser()
        ..addOption('plan')
        ..addOption('baseline');
      for (final key in [..._roles, 'sdk', 'host', 'out']) {
        parser.addOption(key, mandatory: true);
      }
      final opts = parser.parse(args.skip(1));
      _evidence(opts.rest.isEmpty);
      final plan = opts.option('plan') == null
          ? _pins(factory)
          : _referenceJson(file(opts.option('plan')!));
      final report = await captureReferences(
        factory,
        opts.option('host')!,
        {for (final k in _roles) k: folder(opts.option(k)!)},
        folder(opts.option('sdk')!),
        plan,
      );
      var blocked =
          report['gaps'].isNotEmpty ||
          (report['rows'] as Map).values.any((v) => v['blockers'].isNotEmpty);
      if (opts.option('baseline') case final String path) {
        final diff = compareReferences(
          _referenceJson(file(path)),
          report,
          plan,
        );
        report['comparison'] = diff;
        blocked =
            blocked ||
            diff['baseline_gaps'] ||
            (diff['rows'] as Map).values.any(
              (row) => row['changed'].isNotEmpty || row['baseline_blocked'],
            );
      }
      final target = file(opts.option('out')!);
      final stage = target.parent.createTempSync('.preflight-');
      try {
        final copy = File(p.join(stage.path, 'report'))
          ..writeAsStringSync('${_prettyJSON.convert(report)}\n', flush: true);
        _publishNew(copy, target);
      } finally {
        stage.deleteSync(recursive: true);
      }
      return (blocked ? 1 : 0, null);
    default:
      throw const FormatException('Unknown reference operation.');
  }
}
