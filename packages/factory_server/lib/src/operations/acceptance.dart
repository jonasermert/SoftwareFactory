part of '../../factory_server.dart';

const _platformLabels = {
  'pi-arm64': 'Raspberry Pi · ARM64',
  'web-amd64': 'Web · AMD64',
  'windows-amd64': 'Windows · AMD64',
  'hardware': 'Hardware',
  'vm': 'Virtual machine',
  'emulated': 'Emulation',
  'container': 'Container start',
  'login': 'Sign-in',
  'status': 'Status and web files',
  'board': 'Test card',
  'restart': 'Restart',
  'relogin': 'Re-registration',
  'statusAfter': 'Status after restart',
  'persisted': 'Stored data',
  'install': 'Installation',
  'flutter': 'Local Flutter test',
  'backup': 'Backup',
  'rehearsal': 'Restoration sample',
};
const _browsers = ['chromium', 'firefox', 'webkit'],
    _architectures = ['amd64', 'arm64'];
const _reportLimit = 32768;

void _reportDate(String value) {
  final parsed = DateTime.parse(value);
  _evidence(parsed.isUtc);
  final match = RegExp(
    r'^(\d{4})-?(\d\d)-?(\d\d)[T ]([0-9]{2})(?::?([0-9]{2})(?::?([0-9]{2})(?:[.,]\d+)?)?)?(?:Z|[+-](?:[01]\d|2[0-3])(?::?[0-5]\d)?)$',
  ).firstMatch(value);
  _evidence(match != null);
  int part(int index) => int.parse(match![index] ?? '0');
  final date = DateTime.utc(part(1), part(2), part(3));
  _evidence(
    part(1) > 0 &&
        date.year == part(1) &&
        date.month == part(2) &&
        date.day == part(3) &&
        part(4) < 24 &&
        part(5) < 60 &&
        part(6) < 60,
  );
}

RowData platformOverview(
  Directory state,
  String? current, [
  RowData? incoming,
]) {
  final file = File(p.join(state.path, 'platform-acceptance.sqlite3'));
  _evidence(!FileSystemEntity.isLinkSync(file.path));
  if (incoming != null) validatePlatformEvidence(incoming);
  final results = <RowData>[];
  if (incoming != null || file.existsSync()) {
    final db = sql.sqlite3.open(file.path);
    try {
      _protect(file.path, 0x180);
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('BEGIN IMMEDIATE');
      db.execute(
        'CREATE TABLE IF NOT EXISTS evidence (body TEXT PRIMARY KEY,stamp TEXT NOT NULL)',
      );
      if (incoming != null)
        db.execute('INSERT OR IGNORE INTO evidence VALUES (?,?)', [
          _canonical(incoming),
          incoming['createdAt'],
        ]);
      final seen = <(String, String, String)>{};
      for (final r in db.select(
        // All stamps are canonical UTC. Removing the trailing Z makes an
        // exact second sort before its fractional retries, including .001001.
        "SELECT body,stamp FROM evidence ORDER BY rtrim(stamp,'Z') DESC,rowid DESC",
      )) {
        final row = jsonDecode(r['body']) as RowData;
        validatePlatformEvidence(row, stored: true);
        _evidence(r['stamp'] == row['createdAt']);
        final target = row['target'],
            mode = row['mode'],
            commit = row['commit'];
        if (!seen.add((commit, target, mode))) continue;
        final checks = _projectFields(row['checks'], platformSteps[target]!);
        final passed = checks.values.every((v) => v['status'] == 'passed');
        final native =
            mode == 'hardware' || mode == 'vm' && target != 'pi-arm64';
        results.add({
          ...row,
          'checks': checks,
          'current': current == commit,
          'passed': passed,
          'accepted': passed && native && current == commit,
        });
      }
      db.execute('COMMIT');
    } finally {
      db.close();
    }
  }
  return {
    'labels': _platformLabels,
    'results': results,
    'pending': [
      for (final key in platformSteps.keys)
        if (!results.any((r) => r['accepted'] && r['target'] == key)) key,
    ],
  };
}

void _webReport(RowData report) {
  _evidence(
    _keys(report, {
          'schema',
          'commit',
          'clean',
          'host',
          'createdAt',
          'tools',
          'checks',
        }) &&
        const {
          'softwarefactory.web-acceptance.v1',
          'softwarefactory.web-acceptance.v2',
        }.contains(report['schema']) &&
        report['clean'] is bool,
  );
  if (report['commit'] != null || report['clean']) _sha(report['commit']);
  _reportDate(report['createdAt']);
  _evidence(
    RegExp(
      r'^[\p{L}\p{N}_. -]{1,100}$',
      unicode: true,
    ).hasMatch(report['host']),
  );
  final tools = report['tools'] as RowData,
      checks = report['checks'] as RowData;
  _evidence(
    _keys(tools, {
      'git',
      if (report['schema'] == 'softwarefactory.web-acceptance.v2') ...[
        'dart',
        'flutter',
      ] else ...[
        'python',
        'node',
        'npm',
      ],
      'playwright',
      'docker',
      'buildx',
    }),
  );
  for (final value in tools.values) {
    _evidence(
      value == null ||
          RegExp(
            r'^[\p{L}\p{N}_.+,:() /-]{1,160}$',
            unicode: true,
          ).hasMatch(value),
    );
  }
  _evidence(_keys(checks, {'build', 'http', ..._browsers, ..._architectures}));
  for (final entry in checks.values) {
    final seconds = entry['seconds'], reason = entry['reason'];
    _evidence(
      _keys(entry, {'status', 'reason', 'seconds'}) &&
          [
            'passed',
            'failed',
            'missing',
            'skipped',
          ].contains(entry['status']) &&
          reason is String &&
          reason.isNotEmpty &&
          reason.runes.length <= 240 &&
          !RegExp(
            r'[\p{C}\p{Z}]',
            unicode: true,
          ).hasMatch(reason.replaceAll(' ', '')) &&
          seconds is num &&
          seconds >= 0 &&
          seconds <= 86400 &&
          seconds.isFinite,
    );
  }
}

RowData acceptanceSummary(RowData report, String? current) {
  _webReport(report);
  final states = (report['checks'] as Map).values.map(
    (entry) => entry['status'],
  );
  final result =
      states.every((v) => v == 'passed') &&
          report['clean'] &&
          (report['tools'] as Map).values.every(_present)
      ? 'passed'
      : states.contains('failed')
      ? 'failed'
      : 'incomplete';
  final match = current == null || report['commit'] == null
      ? 'unknown'
      : report['commit'] == current
      ? 'current'
      : 'stale';
  return {
    'report': report,
    'current': current,
    'match': match,
    'result': result,
    'accepted': result == 'passed' && match == 'current',
  };
}

RowData? _readAcceptance(File file) {
  _evidence(!FileSystemEntity.isLinkSync(file.path));
  if (!file.existsSync()) return null;
  _evidence(file.lengthSync() <= _reportLimit);
  final data = jsonDecode(file.readAsStringSync()) as RowData;
  _webReport(data);
  return data;
}

Future<String?> installedRevision(Directory root) async {
  try {
    String? sha;
    if (FileSystemEntity.typeSync(p.join(root.path, '.git')) !=
        FileSystemEntityType.notFound) {
      sha = await _inspectGit(root, ['rev-parse', 'HEAD']);
    } else {
      final file = File(p.join(root.path, 'factory-commit.txt'));
      if (file.existsSync()) {
        _evidence(
          !FileSystemEntity.isLinkSync(file.path) && file.lengthSync() <= 1024,
        );
        sha = file.readAsStringSync().trim();
      } else {
        sha = Platform.environment['FACTORY_BUILD_SHA'];
      }
      if (sha == null || sha.isEmpty) {
        final version = File(
          p.join(
            root.path,
            'apps',
            'factory_dashboard',
            'build',
            'web',
            'version.json',
          ),
        );
        _evidence(
          !FileSystemEntity.isLinkSync(version.path) &&
              version.lengthSync() <= _reportLimit,
        );
        sha = jsonDecode(version.readAsStringSync())['commit'];
      }
    }
    _sha(sha);
    return sha;
  } catch (_) {
    return null;
  }
}

extension Acceptance on Dashboard {
  Future<RowData> acceptance(RowData data, RowData user) async {
    if (user['role'] != 'admin') throw const Denied();
    final state = index.state;
    final path = File(
      p.join(
        state.path,
        desktopMode ? 'desktop-acceptance.json' : 'web-acceptance.json',
      ),
    );
    try {
      final current = await installedRevision(index.root);
      RowData? incoming, report;
      if (data['action'] == 'importAcceptance') {
        _evidence(_keys(data, {'action', 'report'}));
        final entry = data['report'] as RowData;
        if (entry['schema'] == platformSchema) {
          _evidence(_canonical(entry).length <= _reportLimit);
          incoming = entry;
        } else {
          _webReport(entry);
          _evidence(utf8.encode(jsonEncode(entry)).length <= _reportLimit);
          _savePrivate(path, entry);
          report = entry;
        }
      } else {
        _evidence(_keys(data, {'action'}) && data['action'] == 'acceptance');
      }
      report ??= _readAcceptance(path);
      return {
        if (report == null) ...{
          'report': null,
          'current': current,
        } else
          ...acceptanceSummary(report, current),
        'platforms': platformOverview(state, current, incoming),
      };
    } on FileSystemException {
      return {'error': 'Acceptance report not available'};
    } on sql.SqliteException {
      return {'error': 'Acceptance report not available'};
    } catch (_) {
      return {'error': 'Invalid acceptance report'};
    }
  }
}

extension _EvidenceOverview on _OperationsPage {
  Future<List<RowData>> evidencePanel() async {
    _allowed(op == '');
    final rows = <List>[];
    final jobs = {
      for (final browser in _browsers)
        'browser ($browser)': ['browser', 'unknown', browser],
      for (final arch in _architectures)
        'container ($arch)': ['docker', arch, 'container'],
      'portable': ['windows', 'amd64', 'portable'],
    };
    for (final run in await _observations()) {
      for (final job in run['jobs']) {
        final system = jobs[job['job']];
        if (system != null)
          rows.add([
            run['commit'],
            ...system,
            'github',
            job['state'],
            _runLink(run),
          ]);
      }
    }
    if (project == 'softwarefactory') {
      for (final target in ['desktop', 'web']) {
        final file = File(
          p.join(app.index.state.path, '$target-acceptance.json'),
        );
        if (!file.existsSync() ||
            FileSystemEntity.isLinkSync(file.path) ||
            file.lengthSync() > _reportLimit)
          continue;
        final report = _readAcceptance(file);
        if (report?['commit'] == null) continue;
        for (final e in (report!['checks'] as Map).entries) {
          final system = _browsers.contains(e.key)
              ? ['browser', 'unknown', e.key]
              : _architectures.contains(e.key)
              ? ['docker', e.key, 'container']
              : ['local', 'unknown', e.key];
          rows.add([
            report['commit'],
            ...system,
            'local',
            e.value['status'],
            p.basename(file.path),
          ]);
        }
      }
      for (final record in platformOverview(app.index.state, null)['results']) {
        rows.add([
          record['commit'],
          ...record['target'].split('-'),
          'acceptance',
          record['mode'],
          record['passed'] ? 'passed' : 'failed',
          '${record["target"]} · ${record["createdAt"]}',
        ]);
      }
    }
    final cards = <RowData>[];
    for (final head in rows.map((r) => r.first as String).toSet()) {
      final report = evidenceMatrix(head, rows);
      cards.add(
        _card(
          head,
          [for (final missing in report['open']) 'Open · $missing'],
          extra: {'export': _prettyJSON.convert(report)},
        ),
      );
      for (final row in report['rows']) {
        cards.add(
          _card(
            row.sublist(1, 6).join(' · '),
            [head, row[6]],
            extra: {'url': row[4] == 'github' ? row[6] : null},
          ),
        );
      }
    }
    return cards;
  }
}

/// Publish a local v1 report exactly once. Revalidate the serialized bytes
/// before exposing the file, and never replace concurrent output.
Future<void> writeWebAcceptance(File destination, RowData report) async {
  _webReport(report);
  final target = destination.absolute;
  _allowed(_featureType(target.path) == FileSystemEntityType.notFound);
  await target.parent.create(recursive: true);
  final stage = await target.parent.createTemp('.web-acceptance-');
  try {
    final candidate = File(p.join(stage.path, 'report.json'));
    await candidate.writeAsString(_prettyJSON.convert(report), flush: true);
    _allowed(
      const DeepCollectionEquality().equals(_readAcceptance(candidate), report),
    );
    _moveNew(candidate, target);
  } finally {
    await stage.delete(recursive: true);
  }
}
