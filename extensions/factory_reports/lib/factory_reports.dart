import 'dart:math';

import 'package:collection/collection.dart';
import 'package:factory_core/factory_core.dart';
import 'package:unorm_dart/unorm_dart.dart' as unicode;
import 'package:path/path.dart' as p;

part 'src/analysis/descriptions.dart';
part 'src/analysis/desktop_observations.dart';
part 'src/analysis/feature_files.dart';
part 'src/planning/acceptance_catalog.dart';
part 'src/planning/proofs.dart';
part 'src/planning/planning.dart';
part 'src/planning/pilot_costs.dart';
part 'src/labs/trials.dart';
part 'src/labs/trial_data.dart';
part 'src/analysis/integrity.dart';
part 'src/analysis/tree.dart';
part 'src/reviews/flutter.dart';
part 'src/analysis/machines.dart';
part 'src/planning/costs.dart';
part 'src/planning/orders.dart';
part 'src/planning/tasks.dart';
part 'src/analysis/ci.dart';
part 'src/analysis/testing.dart';
part 'src/planning/runs.dart';

typedef _Map = Map<String, dynamic>;

bool populated(Object? value) => switch (value) {
  null || false || 0 || '' => false,
  Iterable v => v.isNotEmpty,
  Map v => v.isNotEmpty,
  _ => true,
};
List<_Map> _rows(_Map data, String key) =>
    ((data[key] ?? []) as List).cast<_Map>();
Map<K, int> _counts<K>(Iterable<K> keys) {
  final values = <K, int>{};
  for (final key in keys) {
    values[key] = (values[key] ?? 0) + 1;
  }
  return values;
}

List<MapEntry<K, int>> _common<K>(Iterable<K> keys) {
  final items = _counts(keys).entries.toList();
  mergeSort(items, compare: (a, b) => b.value.compareTo(a.value));
  return items;
}

num _median(Iterable values) {
  final sorted = values.cast<num>().sorted();
  final i = sorted.length ~/ 2;
  return sorted.length.isOdd ? sorted[i] : (sorted[i] + sorted[i - 1]) / 2;
}

String _day(num time) => DateTime.fromMillisecondsSinceEpoch(
  (time * 1000).floor(),
  isUtc: true,
).toIso8601String().substring(0, 10);
double _round(num value, [int digits = 2]) =>
    double.parse(value.toStringAsFixed(digits));
String _caseFold(String value) =>
    value.toLowerCase().replaceAll('ß', 'ss').replaceAll('ς', 'σ');
List evaluateReport(int phase, _Map snapshot) {
  if (phase < 101 || phase > 200) throw const FormatException('Unknown report');
  return switch ((phase - 101) ~/ 10) {
    0 => _tasks(phase, snapshot),
    1 => _runs(phase, snapshot),
    2 => _ci(phase, snapshot),
    3 => _testing(phase, snapshot),
    4 => _orders(phase, snapshot),
    5 => _costs(phase, snapshot),
    6 => _machines(phase, snapshot),
    7 => _flutter(phase, snapshot),
    8 => _tree(phase, snapshot),
    9 => _integrity(phase, snapshot),
    _ => throw const FormatException('Unknown report'),
  };
}

int _cmp(List a, List b) {
  for (var i = 0; i < min(a.length, b.length); i++) {
    final int delta = a[i].compareTo(b[i]);
    if (delta != 0) return delta;
  }
  return a.length.compareTo(b.length);
}
