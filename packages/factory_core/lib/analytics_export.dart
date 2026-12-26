/// Report and CSV checks shared by the browser and desktop dashboard.
import 'src/unique_json.dart';

typedef _Row = Map<String, dynamic>;

const periods = ['day', 'week', 'month'];

const _states = [
  'passed',
  'failed',
  'timeout',
  'repaired',
  'blocked',
  'cancelled',
];

Never _invalid() => throw const FormatException('Invalid analytics response');

int _checkSummary(Object? value) {
  if (value is! _Row) _invalid();
  final runs = value['runs'];
  if (runs is! int || runs < 0) _invalid();
  var counted = 0;
  for (final field in [..._states, 'timed', 'costed', 'measured']) {
    final n = value[field];
    if (n is! int || n < 0 || n > runs) _invalid();
    if (_states.contains(field)) counted += n;
  }
  if (counted != runs) _invalid();
  for (final code in ['EUR', 'USD']) {
    final cost = value[code];
    if (cost != null && (cost is! int || cost < 0)) _invalid();
  }
  for (final field in ['averageSeconds', 'utilization']) {
    final amount = value[field];
    if (amount != null && (amount is! num || amount < 0)) _invalid();
  }
  return runs;
}

/// Bind exports to the selected scope and to the exact rows shown in the UI.
/// An expired login, mixed report or incomplete chart is a failed fetch.
_Row decodeAnalyticsPayload(
  String body, {
  required String unit,
  required String? project,
}) {
  final payload = decodeUniqueJson(body);
  if (payload is! _Row || payload.containsKey('error')) _invalid();
  final report = payload['report'];
  if (report is! _Row ||
      !periods.contains(unit) ||
      report['unit'] != unit ||
      !report.containsKey('project') ||
      report['project'] != project) {
    _invalid();
  }
  final stamp = report['asOf'];
  if (stamp is! String ||
      stamp.length < 16 ||
      DateTime.tryParse(stamp) == null) {
    _invalid();
  }
  final runs = _checkSummary(report['total']);
  for (final group in ['timeline', 'projects', 'workers']) {
    final rows = report[group];
    if (rows is! _Row || group == 'timeline' && rows.isEmpty) _invalid();
    var count = 0;
    for (final entry in rows.entries) {
      if (group == 'projects' && project != null && entry.key != project) {
        _invalid();
      }
      if (group == 'timeline' &&
          (!RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(entry.key) ||
              DateTime.tryParse(entry.key) == null)) {
        _invalid();
      }
      count += _checkSummary(entry.value);
    }
    if (count != runs) _invalid();
  }
  if (payload['csv'] != analyticsCsv(report)) _invalid();
  return payload;
}

String analyticsCsv(_Row report) {
  final out = StringBuffer();
  Object? cell(String field, Object? value) {
    // JavaScript parses 2.0 as 2. Both engines emit a decimal for a
    // measured mean or utilization, including zero.
    if ((field == 'averageSeconds' || field == 'utilization') &&
        value is num &&
        value % 1 == 0) {
      return value.toStringAsFixed(1);
    }
    return value;
  }

  String quote(Object? value) {
    final text = value?.toString() ?? '';
    return text.contains(RegExp('[,"\\r\\n]'))
        ? '"${text.replaceAll('"', '""')}"'
        : text;
  }

  void write(List<dynamic> row) => out.write('${row.map(quote).join(",")}\r\n');
  final fields = (report['total'] as _Row).keys;
  write([
    'unit',
    'project',
    'asOf',
    'group',
    'key',
    for (final f in fields) f == 'EUR' || f == 'USD' ? '${f}Micros' : f,
  ]);
  for (final group in ['total', 'timeline', 'projects', 'workers']) {
    final rows =
        group == 'total' ? {'all': report[group]} : report[group] as _Row;
    for (final key in rows.keys) {
      write([
        report['unit'],
        report['project'],
        report['asOf'],
        group,
        key,
        for (final field in fields) cell(field, rows[key][field]),
      ]);
    }
  }
  return out.toString();
}
