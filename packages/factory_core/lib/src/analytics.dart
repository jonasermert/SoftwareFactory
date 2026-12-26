import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../analytics_export.dart';
import 'reporting.dart';
import 'history.dart';

typedef _Row = Map<String, dynamic>;

_Row _usage(RunSummary run, Set<String> workers) {
  final folder = p.join(p.dirname(run.path), 'usage');
  final file = File(p.join(folder, p.basename(run.path)));
  try {
    if (FileSystemEntity.isLinkSync(folder) ||
        FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        file.lengthSync() > 8192)
      return {};
    final record = jsonDecode(file.readAsStringSync());
    if (record is! _Row ||
        record['project'] != run.row['project'] ||
        run.row['head'] == '' ||
        record['head'] != run.row['head'])
      return {};
    final values = <String, dynamic>{};
    if (workers.contains(record['worker'])) values['worker'] = record['worker'];
    if (!const ['invoice', 'meter', 'provider'].contains(record['source']))
      return values;
    final amount = record['costMicros'], currency = record['currency'];
    if (amount is int &&
        amount >= 0 &&
        amount <= 1000000000000 &&
        (currency == 'EUR' || currency == 'USD'))
      values[currency] = amount;
    final busy = record['busySeconds'], capacity = record['capacitySeconds'];
    if (values.containsKey('worker') &&
        busy is int &&
        capacity is int &&
        busy >= 0 &&
        busy <= capacity &&
        capacity > 0 &&
        capacity <= 86400) {
      values['busy'] = busy;
      values['capacity'] = capacity;
    }
    return values;
  } on FileSystemException {
    return {};
  } on FormatException {
    return {};
  } on StackOverflowError {
    return {};
  }
}

class _Summary {
  final values = <String, dynamic>{
    'runs': 0,
    for (final key in runStates.toList()..sort()) key: 0,
    'timed': 0,
    'costed': 0,
    'EUR': null,
    'USD': null,
    'measured': 0,
  };
  double seconds = 0;
  int busy = 0, capacity = 0;
  void add(_Row row, _Row usage) {
    values['runs']++;
    values[row['status']]++;
    if (row.containsKey('seconds')) {
      values['timed']++;
      seconds += row['seconds'] as num;
    }
    for (final code in ['EUR', 'USD']) {
      if (usage.containsKey(code)) {
        values[code] = (values[code] ?? 0) + usage[code];
        values['costed']++;
      }
    }
    if (usage.containsKey('capacity')) {
      values['measured']++;
      busy += usage['busy'] as int;
      capacity += usage['capacity'] as int;
    }
  }

  _Row result() => {
    ...values,
    'averageSeconds':
        values['timed'] == 0 ? null : reportSeconds(seconds / values['timed']),
    'utilization': capacity == 0 ? null : reportPercentage(busy, capacity),
  };
}

_Row analyzeRuns(
  Directory folder, {
  required Set<String> catalog,
  required Set<String> workers,
  String unit = 'day',
  String? project,
  DateTime? now,
  Set<String>? allowed,
}) {
  if (!periods.contains(unit) ||
      (project != null && !catalog.contains(project)))
    throw const FormatException('Invalid analytics filter');
  final utc = (now ?? DateTime.now()).toUtc();
  final today = DateTime.utc(utc.year, utc.month, utc.day);
  final timeline = <DateTime, _Summary>{
    for (var i = unit == 'day' ? 13 : 11; i >= 0; i--)
      switch (unit) {
        'month' => DateTime.utc(today.year, today.month - i),
        'week' => today.subtract(Duration(days: today.weekday - 1 + i * 7)),
        _ => today.subtract(Duration(days: i)),
      }: _Summary(),
  };
  final total = _Summary();
  final projects = <String, _Summary>{}, people = <String, _Summary>{};
  for (final run in readRuns(folder)) {
    final key = run.row['project'] as String;
    if ((allowed != null && !allowed.contains(key)) ||
        (project != null && project != key) ||
        run.stamp.isAfter(utc) ||
        run.stamp.isBefore(timeline.keys.first))
      continue;
    final day = timeline.keys.lastWhere((d) => !d.isAfter(run.stamp));
    final usage = _usage(run, workers);
    for (final summary in [
      total,
      timeline[day]!,
      projects.putIfAbsent(key, _Summary.new),
      people.putIfAbsent(usage['worker'] ?? '', _Summary.new),
    ]) {
      summary.add(run.row, usage);
    }
  }
  _Row sorted(Map<String, _Summary> groups) => {
    for (final k in groups.keys.toList()..sort()) k: groups[k]!.result(),
  };
  return {
    'unit': unit,
    'project': project,
    'asOf': '${utc.toIso8601String().substring(0, 19)}+00:00',
    'total': total.result(),
    'timeline': {
      for (final e in timeline.entries)
        e.key.toIso8601String().substring(0, 10): e.value.result(),
    },
    'projects': sorted(projects),
    'workers': sorted(people),
  };
}
