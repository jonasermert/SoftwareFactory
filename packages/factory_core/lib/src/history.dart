import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'reporting.dart';

const runStates = {
  'passed',
  'failed',
  'blocked',
  'cancelled',
  'timeout',
  'repaired',
};
const _diagnoses = {
  'coverage',
  'format',
  'analysis',
  'test',
  'build',
  'dependencies',
  'unknown',
  'timeout',
  'cancelled',
  'blocked',
};
typedef RunSummary = ({DateTime stamp, String path, Map<String, dynamic> row});

String _stamp(DateTime value) {
  final iso = value.toUtc().toIso8601String();
  final micros = value.millisecond * 1000 + value.microsecond;
  return iso.split('.').first +
      (micros == 0 ? '' : '.' + micros.toString().padLeft(6, '0')) +
      '+00:00';
}

// DateTime.parse carries invalid fields into the next month or day. Check
// the local calendar before applying its offset to the UTC sort key.
final _recordedAt = RegExp(
  r'^(\d{4})-?(\d{2})-?(\d{2})[ Tt](\d{2})(?::?(\d{2})(?::?(\d{2})'
  r'(?:[.,]\d+)?)?)? ?(?:[zZ]|[+-](\d{2})(?::?(\d{2}))?)$',
);

DateTime _runStamp(String value) {
  final fields = _recordedAt.firstMatch(value);
  if (fields == null) throw const FormatException('Invalid report timestamp');
  int field(int index) => int.parse(fields[index] ?? '0');
  final year = field(1), month = field(2), day = field(3);
  final date = DateTime.utc(year, month, day);
  if (year == 0 ||
      date.year != year ||
      date.month != month ||
      date.day != day ||
      field(4) > 23 ||
      field(5) > 59 ||
      field(6) > 59 ||
      field(7) > 23 ||
      field(8) > 59) {
    throw const FormatException('Invalid report timestamp');
  }
  final stamp = DateTime.parse(value);
  if (!stamp.isUtc || stamp.year < 1 || stamp.year > 9999) {
    throw const FormatException('Invalid UTC timestamp');
  }
  return stamp;
}

/// Whitelist output fields. Never expose raw command arguments or logs.
RunSummary summarizeRun(Map<String, dynamic> data, String path) {
  final project = data['project'],
      head = data.containsKey('head') ? data['head'] : '',
      entries = data.containsKey('steps') ? data['steps'] : const [],
      raw = data['recordedAt'];
  if (project is! String ||
      !RegExp(
        data['local'] == true ? r'^[a-z][a-z0-9_]*$' : r'^[a-z0-9][a-z0-9-]*$',
      ).hasMatch(project) ||
      !runStates.contains(data['status']) ||
      entries is! List ||
      head is! String ||
      !RegExp(r'^[0-9a-f]{0,64}$').hasMatch(head) ||
      raw is! String)
    throw const FormatException('Invalid reporting format');
  final stamp = _runStamp(raw);
  final steps = <Map<String, dynamic>>[];
  for (final step in entries) {
    if (step is! Map) throw const FormatException('Invalid step');
    final argv = step.containsKey('argv') ? step['argv'] : const [];
    if (argv is! List ||
        !argv.every((s) => s is String) ||
        !{...runStates, 'skipped'}.contains(step['status']))
      throw const FormatException('Invalid step');
    var name =
        argv.isNotEmpty && ['flutter', 'dart'].contains(argv.first)
            ? argv.first as String
            : 'check';
    if (argv.length > 1 &&
        ['test', 'format', 'pub', 'analyze'].contains(argv[1])) {
      name += ' ' + argv[1];
    } else if (argv.length > 2 && argv[1] == '-m') {
      name =
          ['scripts.sync', 'scripts.knowledge', 'unittest'].contains(argv[2])
              ? argv[2]
              : 'module';
    }
    final seconds = step['seconds'];
    steps.add({
      'name': name,
      'status': step['status'],
      if (seconds is num && seconds.isFinite && seconds >= 0 && seconds < 86400)
        'seconds': seconds,
      if (step['exit_code'] is int) 'exitCode': step['exit_code'],
    });
  }
  final row = <String, dynamic>{
    'project': project,
    'head': head,
    'status': data['status'],
    'recordedAt': _stamp(stamp),
    'steps': steps,
    if (_diagnoses.contains(data['diagnosis'])) 'diagnosis': data['diagnosis'],
  };
  final executed = steps.where((step) => step['status'] != 'skipped');
  if (executed.isNotEmpty &&
      executed.every((step) => step.containsKey('seconds'))) {
    row['seconds'] = reportSeconds(
      executed.fold<double>(0, (n, step) => n + step['seconds']),
    );
  }
  final cov = data['coverage'];
  if (cov is Map) {
    final hit = cov['covered'], total = cov['total'], min = cov['minimum'];
    if (hit is int &&
        total is int &&
        min is int &&
        hit >= 0 &&
        hit <= total &&
        total > 0 &&
        min >= 0 &&
        min <= 100) {
      row['coverage'] = {
        'covered': hit,
        'total': total,
        'minimum': min,
        'percent': reportPercentage(hit, total),
      };
    }
  }
  return (stamp: stamp, path: path, row: row);
}

List<RunSummary> readRuns(
  Directory folder, {
  Set<String> seen = const {},
  bool includeLocal = true,
}) {
  final runs = <RunSummary>[];
  if (!folder.existsSync()) return runs;
  for (final file in folder.listSync(followLinks: false).whereType<File>()) {
    try {
      if (!file.path.endsWith('.json') ||
          seen.contains(file.path) ||
          file.lengthSync() > 2000000)
        continue;
      final data = jsonDecode(file.readAsStringSync());
      if (data is! Map<String, dynamic> ||
          (!includeLocal && data['local'] == true))
        continue;
      runs.add(summarizeRun(data, file.path));
    } on FormatException {
      continue;
    } on FileSystemException {
      continue;
    } on TypeError {
      continue;
    } on NoSuchMethodError {
      continue;
    } on RangeError {
      continue;
    } on StackOverflowError {
      continue;
    }
  }
  runs.sort(
    (a, b) =>
        a.stamp == b.stamp
            ? b.path.compareTo(a.path)
            : b.stamp.compareTo(a.stamp),
  );
  return runs;
}

// The dashboard's read-only report mount is optional. A denied directory
// must not prevent login or expose the previous contents of a cached mount.
// Operator history and quality evidence keep propagating directory errors.
List<RunSummary> _publicHistory(Directory folder) {
  try {
    return readRuns(folder, includeLocal: false);
  } on FileSystemException {
    return const [];
  }
}

List<Map<String, dynamic>> recentRuns(Directory folder) => [
  for (final run in _publicHistory(folder).take(100))
    {
      ...run.row,
      'recordedAt':
          _stamp(run.stamp).substring(0, 19).replaceFirst('T', ' ') + ' UTC',
      'runId': sha256
          .convert(utf8.encode('${p.basename(run.path)}|${_stamp(run.stamp)}'))
          .toString()
          .substring(0, 24),
      'head':
          run.row['head'].isEmpty
              ? '—'
              : (run.row['head'] as String).split('').take(12).join(),
    },
];
