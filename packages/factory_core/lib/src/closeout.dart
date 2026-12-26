import 'dart:convert';
import 'dart:io';
import 'unique_json.dart';

typedef IssueRegister = Map<int, ({int phase, String reason})>;

/// Each of the three allowed columns has a restricted alphabet. Quoted and
/// bare fields are both valid, but no value may contain a quote or delimiter.
IssueRegister readCloseoutRegister(String csv) {
  final rows = <int, ({int phase, String reason})>{};
  final phases = <int>{};
  final lines = const LineSplitter().convert(
    csv.startsWith('\ufeff') ? csv.substring(1) : csv,
  );
  String unquote(String value) =>
      value.length >= 2 && value.startsWith('"') && value.endsWith('"')
          ? value.substring(1, value.length - 1)
          : value;
  List<String> fields(String line) => line.split(',').map(unquote).toList();
  if (lines.isEmpty ||
      fields(lines.first).join(',') != 'phase,issue,state_reason') {
    throw const FormatException('Check register columns');
  }
  for (final line in lines.skip(1)) {
    if (line.isEmpty) continue;
    final values = fields(line);
    if (values.length != 3)
      throw const FormatException('Check register columns');
    final phase = int.parse(values[0].trim(), radix: 10);
    final number = int.parse(values[1].trim(), radix: 10);
    final reason = values[2];
    if (phase < 1 ||
        phase > 1000 ||
        number < 1 ||
        !phases.add(phase) ||
        rows.containsKey(number) ||
        !['completed', 'not_planned'].contains(reason)) {
      throw const FormatException('Invalid or duplicate register row');
    }
    rows[number] = (phase: phase, reason: reason);
  }
  if (rows.isEmpty) throw const FormatException('Empty register');
  return rows;
}

Map<String, dynamic> reconcileCloseout(
  IssueRegister register,
  List<dynamic> issues,
) {
  final titlePattern = RegExp(r'^Phase ([1-9][0-9]*) · ');
  final extra = <int>[], seen = <int>{};
  final mismatches = <Map<String, dynamic>>[];
  final counts = <String, int>{};
  for (final data in issues) {
    final number = data['number'];
    if (number is! int || number < 1 || !seen.add(number)) {
      throw const FormatException('Invalid or duplicate issue number');
    }
    final match = titlePattern.firstMatch(data['title']);
    final phase = match == null ? null : int.tryParse(match[1]!);
    final state = (data['state'] as String).toLowerCase();
    final reason = ((data['stateReason'] ?? '') as String).toLowerCase();
    final row = register[number];
    if (row == null) {
      if (state == 'open' && phase != null && phase <= 1000) extra.add(number);
      continue;
    }
    final problem =
        phase != row.phase
            ? 'phase'
            : state != 'closed'
            ? 'state'
            : row.reason != reason
            ? 'reason'
            : null;
    if (problem == null) {
      counts.update(reason, (n) => n + 1, ifAbsent: () => 1);
    } else {
      mismatches.add({
        'issue': number,
        'problem': problem,
        if (problem == 'reason') 'expected': row.reason,
      });
    }
  }
  mismatches.sort((a, b) => (a['issue'] as int).compareTo(b['issue']));
  return {
    'expected': register.length,
    'verified': counts,
    'missing': register.keys.where((id) => !seen.contains(id)).toList()..sort(),
    'mismatch': mismatches,
    'extraOpen': extra..sort(),
    'release': null,
  };
}

Map<String, dynamic> verifyCloseout(File register, File export) {
  const limit = 16 * 1024 * 1024;
  if (export.lengthSync() > limit)
    throw const FormatException('Export too large');
  final bytes = export.readAsBytesSync();
  if (bytes.length > limit) throw const FormatException('Export too large');
  return reconcileCloseout(
    readCloseoutRegister(register.readAsStringSync()),
    decodeUniqueJson(utf8.decode(bytes)) as List,
  );
}
