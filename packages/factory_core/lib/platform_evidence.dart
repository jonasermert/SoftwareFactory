import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;

typedef _Row = Map<String, dynamic>;

void _evidence(bool condition) {
  if (!condition) throw const FormatException('Invalid platform evidence');
}

bool _keys(_Row row, Set<String> expected) =>
    row.length == expected.length && expected.containsAll(row.keys);
const _webSteps = [
  'container',
  'login',
  'status',
  'board',
  'restart',
  'relogin',
  'statusAfter',
  'persisted',
];
const platformSteps = {
  'pi-arm64': _webSteps,
  'web-amd64': _webSteps,
  'windows-amd64': [
    'install',
    'login',
    'flutter',
    'backup',
    'restart',
    'relogin',
    'persisted',
    'rehearsal',
  ],
};
const platformSchema = 'softwarefactory.platform.v1';

/// New v1 reports use whole UTC seconds so both readers can open the store.
/// Earlier Dart imports could include fractional seconds. Preserve those
/// records on read without relaxing the import contract.
void validatePlatformEvidence(_Row row, {bool stored = false}) {
  _evidence(
    _keys(row, {
          'schema',
          'target',
          'mode',
          'commit',
          'createdAt',
          'version',
          'runtime',
          'checks',
        }) &&
        row['schema'] == platformSchema &&
        platformSteps.containsKey(row['target']) &&
        ['hardware', 'vm', 'emulated'].contains(row['mode']),
  );
  _evidence(RegExp(r'^[0-9a-f]{40}$').hasMatch(row['commit']));
  final parsed = DateTime.parse(row['createdAt']);
  _evidence(
    parsed.isUtc &&
        parsed.year > 0 &&
        (stored || (parsed.millisecond == 0 && parsed.microsecond == 0)) &&
        parsed.toIso8601String().replaceFirst('.000Z', 'Z') ==
            row['createdAt'] &&
        !parsed.isAfter(DateTime.now().toUtc()),
  );
  for (final key in ['version', 'runtime']) {
    _evidence(
      RegExp(
        r'^[0-9]{1,6}(?:\.[0-9]{1,6}){1,4}(?:-rc\.[0-9]{1,6})?$',
      ).hasMatch(row[key]),
    );
  }
  _evidence(row['checks'] is _Row);
  final checks = row['checks'] as _Row, steps = platformSteps[row['target']]!;
  _evidence(_keys(checks, steps.toSet()));
  var stopped = false;
  for (final name in steps) {
    final item = checks[name] as _Row, ms = item['ms'];
    _evidence(
      _keys(item, {'status', 'ms'}) && ms is int && ms >= 0 && ms <= 86400000,
    );
    if (stopped) {
      _evidence(item['status'] == 'skipped' && ms == 0);
    } else {
      _evidence(['passed', 'failed'].contains(item['status']));
      stopped = item['status'] == 'failed';
    }
  }
}

/// Ordered, anonymous measurements. An error stops the sequence, and all
/// unattempted steps are explicitly skipped in the resulting evidence.
final class PlatformEvidence {
  PlatformEvidence({
    required this.target,
    required this.mode,
    required this.commit,
    required this.version,
    required this.runtime,
  }) {
    _evidence(platformSteps.containsKey(target));
  }
  final String target, mode, commit, version, runtime;
  final _checks = <_Row>[];
  bool _running = false;
  List<String> get _steps => platformSteps[target]!;
  Future<T> measure<T>(String key, Future<T> Function() task) async {
    if (_running ||
        _checks.length == _steps.length ||
        key != _steps[_checks.length] ||
        (_checks.isNotEmpty && _checks.last['status'] != 'passed')) {
      throw StateError('Unexpected platform check');
    }
    _running = true;
    final clock = Stopwatch()..start();
    var status = 'failed';
    try {
      final result = await task();
      status = 'passed';
      return result;
    } finally {
      _running = false;
      _checks.add({
        'status': status,
        'ms': (clock.elapsedMicroseconds / 1000).round(),
      });
      stdout.writeln('$key $status');
    }
  }

  Map<String, dynamic> report() {
    if (_running) throw StateError('Platform check still running');
    final row = <String, dynamic>{
      'schema': platformSchema,
      'commit': commit,
      'version': version,
      'target': target,
      'mode': mode,
      'runtime': runtime,
      'checks': <String, dynamic>{
        for (final (index, name) in _steps.indexed)
          name:
              index < _checks.length
                  ? Map<String, dynamic>.of(_checks[index])
                  : {'status': 'skipped', 'ms': 0},
      },
      'createdAt':
          DateTime.now().toUtc().toIso8601String().split('.').first + 'Z',
    };
    validatePlatformEvidence(row);
    return row;
  }

  Future<File> save(Directory output) async {
    final body = const JsonEncoder.withIndent('  ').convert(report());
    await output.create(recursive: true);
    final dest = File(p.join(output.path, '$target-$mode-$commit.json'));
    final temporary = await output.createTemp('.report-');
    try {
      final file = await File(
        p.join(temporary.path, 'evidence'),
      ).writeAsString(body, flush: true);
      return await file.rename(dest.path);
    } finally {
      await temporary.delete(recursive: true);
    }
  }
}
