import 'src/unique_json.dart';

Never _invalid() => throw const FormatException('Invalid public status');

bool _validDay(String date) {
  final parsed = DateTime.tryParse('${date}T00:00:00Z');
  return date.length == 10 &&
      parsed != null &&
      parsed.toIso8601String().startsWith(date);
}

bool _seconds(Object? value) =>
    value is int && value >= 0 && value <= 253402300799;

// Keep the full 90-day sum exactly representable in JavaScript.
const _maxDailyCount = 0x1fffffffffffff ~/ 90;

/// Check the entire observation before replacing the last good dashboard.
/// Both the reference and Dart samplers emit UTC timestamps, nullable probes,
/// daily `[passed, total]` counts and epoch seconds for incident boundaries.
Map<String, dynamic> decodePublicStatus(String body) {
  final data = decodeUniqueJson(body);
  if (data is! Map<String, dynamic> || data.containsKey('error')) _invalid();
  final at = data['at'];
  final parts = data['components'];
  final incidents = data['incidents'];
  final history = data['history'] ?? const {};
  final bulletins = data['bulletins'] ?? const [];
  if (at is! String ||
      !RegExp(
        r'^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d+)?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$',
      ).hasMatch(at) ||
      !_validDay(at.substring(0, 10)) ||
      DateTime.tryParse(at)?.isUtc != true ||
      data['stored'] != null && data['stored'] is! bool ||
      parts is! Map ||
      parts.values.any((value) => value != null && value is! bool) ||
      incidents is! List ||
      history is! Map ||
      bulletins is! List) {
    _invalid();
  }
  for (final days in history.values) {
    if (days is! Map) _invalid();
    for (final entry in days.entries) {
      final pair = entry.value;
      if (!_validDay(entry.key) ||
          pair is! List ||
          pair.length != 2 ||
          pair[0] is! int ||
          pair[1] is! int ||
          pair[0] < 0 ||
          pair[0] > pair[1] ||
          pair[1] <= 0 ||
          pair[1] > _maxDailyCount) {
        _invalid();
      }
    }
  }
  final seen = <(String, int)>{};
  for (final item in incidents) {
    if (item is! Map ||
        item['component'] is! String ||
        !_seconds(item['start']) ||
        !seen.add((item['component'], item['start'])) ||
        item['end'] != null &&
            (!_seconds(item['end']) || item['end'] < item['start'])) {
      _invalid();
    }
  }
  for (final row in bulletins) {
    if (row is! Map ||
        row['component'] is! String ||
        row['published'] is! String) {
      _invalid();
    }
  }
  return data;
}
