import 'dart:convert';

typedef BenchRow = Map<String, dynamic>;

class BenchSeries {
  BenchSeries(this.project, this.runs);
  final String project;
  final List<BenchRow> runs;
  BenchRow get last => runs.first;
  int get count => last['count'];
  int get passed => runs.where((r) => r['status'] == 'passed').length;
  bool get complete =>
      runs.length == count &&
      runs.every((r) => const {'passed', 'failed'}.contains(r['status']));
  double? get score => complete ? 100 * passed / count : null;
  double get seconds =>
      runs.fold<double>(0, (n, r) => n + r['seconds']) / runs.length;
  String get title =>
      '${last["branch"]} · ${last["commit"].toString().substring(0, 8)}';
  String get date =>
      DateTime.parse(last['started']).toLocal().toString().substring(0, 19);
  BenchSeries? baseline;
  bool get regression => baseline != null && score! < baseline!.score!;
  BenchRow get summary => {
    'project': project,
    'mode': last['mode'],
    'branch': last['branch'],
    'commit': last['commit'],
    'series': last['series'],
    'lastStarted': last['started'],
    'count': count,
    'recorded': runs.length,
    'passed': passed,
    'score': score,
    'meanSeconds': seconds,
    'previousScore': baseline?.score,
    'regression': baseline == null ? null : regression,
  };
}

// The engine returns the newest completed run first, including aborted runs.
List<BenchSeries> seriesFor(
  String project,
  List<BenchRow> history,
  String mode,
  int count,
) {
  final groups = <String, List<BenchRow>>{};
  for (final row in history) {
    if (row['trigger'] == 'bench' &&
        row['mode'] == mode &&
        row['count'] == count) {
      (groups[row['series']] ??= []).add(row);
    }
  }
  final result = [for (final runs in groups.values) BenchSeries(project, runs)];
  final prior = <(String, String), BenchSeries>{};
  for (final s in result.reversed.where((s) => s.complete)) {
    final key = (s.last['branch'] as String, s.last['directory'] as String);
    s.baseline = prior[key];
    prior[key] = s;
  }
  return result;
}

String benchExport(List<BenchSeries> series, String format) {
  if (format == 'json') {
    return const JsonEncoder.withIndent('  ').convert([
      for (final s in series)
        {
          ...s.summary,
          'runs': [
            for (final r in s.runs.reversed)
              {
                for (final k in ['attempt', 'started', 'status', 'seconds'])
                  k: r[k],
              },
          ],
        },
    ]);
  }
  String cell(Object? value) {
    var s = value?.toString() ?? '';
    if (RegExp(r'^\s*[=+@-]|^[\t\r\n]').hasMatch(s)) s = "'$s";
    return '"${s.replaceAll('"', '""')}"';
  }

  return [
    series.first.summary.keys.join(','),
    for (final s in series) s.summary.values.map(cell).join(','),
  ].join('\r\n');
}
