part of '../../factory_reports.dart';

const phaseAge = 30 * 86400;
String personKey(String name) => _caseFold(name.trim());
bool differentPeople(dynamic first, dynamic second) =>
    first is String &&
    second is String &&
    personKey(first).isNotEmpty &&
    personKey(second).isNotEmpty &&
    personKey(first) != personKey(second);

String labStatus(_Map? row, String? head, int clock) {
  if (row == null || row.isEmpty) return 'open';
  if (!populated(head) || row['commit'] != head) return 'different commit';
  final at = row['submitted'];
  if (at is! int || at > clock || clock - at > phaseAge) return 'expired';
  if (!row.containsKey('review')) return 'Review pending';
  return row['review']['accepted'] == true ? 'verified' : 'Changes requested';
}

String acceptanceStatus(_Map? row, _Map item, String? head, int clock) {
  if (row == null || row.isEmpty) return 'open';
  if (!populated(head) || row['commit'] != head) return 'different commit';
  if (row['contract'] != orderHash(item) || row['issue'] != item['issue'])
    return 'Criteria modified';
  final at = row['time'];
  if (at is! int || at < 0 || at > clock) return 'Check time';
  final review = row['review'];
  if (!populated(review)) return 'Review pending';
  final time = review['time'];
  if (!differentPeople(row['author'], review['actor']) ||
      time is! int ||
      time < at ||
      time > clock)
    return 'Review review';
  return review['accepted'] == true ? 'verified' : 'Changes requested';
}

_Map phaseOverview(
  String project,
  String? head,
  int clock,
  Map<int, _Map> latest,
) {
  final rows = <_Map>[];
  for (final pack in acceptancePacks.values) {
    for (final item in (pack['cases'] as List).cast<_Map>()) {
      final number = item['phase'];
      rows.add({
        'phase': number,
        'issue': item['issue'],
        'section': (pack['title'] as String).substring('Acceptance · '.length),
        'status': acceptanceStatus(latest[number], item, head, clock),
      });
    }
  }
  for (final e in labIssues.entries) {
    final start = int.parse(e.key);
    for (final (i, issue) in (e.value['issues'] as List).indexed) {
      final number = start + i;
      final record = latest[number];
      var status = labStatus(record, head, clock);
      if (status == 'verified' &&
          !differentPeople(record!['review']['reviewer'], record['author']))
        status = 'Review review';
      rows.add({
        'phase': number,
        'issue': issue,
        'section': "$start–${start + 9} · ${e.value['title']}",
        'status': status,
      });
    }
  }
  rows.sort((a, b) => (a['phase'] as int).compareTo(b['phase']));
  for (final key in ['phase', 'issue']) {
    if (rows.map((item) => item[key]).toSet().length != rows.length)
      throw const FormatException('Duplicate phase or issue');
  }
  return {
    'schema': 'factory.phase-evidence.v1',
    'project': project,
    'commit': head,
    'asOf': clock,
    'counts': _counts(rows.map((r) => r['status'] as String)),
    'entries': rows,
    'release': null,
  };
}

List<_Map> phasePriorities(Map<int, String> statuses) {
  const order = [
    'Changes requested',
    'different commit',
    'expired',
    'open',
    'Review pending',
  ];
  final gaps = <_Map>[];
  for (final group in reviewGroups) {
    for (int n = group['start'] as int; n < (group['stop'] as int); n++) {
      final status = statuses[n]!;
      if (status == 'verified') continue;
      final (level, reason) = switch (status) {
        'Changes requested' => (1, 'Test returned'),
        _ when group['risk'] != null => (1, group['risk']),
        'different commit' || 'expired' => (2, 'Renewing proof'),
        _ => (3, 'Confirmation missing'),
      };
      gaps.add({
        'phase': n,
        'topic': group['title'],
        'status': status,
        'priority': level,
        'reason': reason,
      });
    }
  }
  return gaps..sort((a, b) {
    final level = (a['priority'] as int).compareTo(b['priority']);
    if (level != 0) return level;
    final rank = order
        .indexOf(a['status'])
        .compareTo(order.indexOf(b['status']));
    return rank != 0 ? rank : (a['phase'] as int).compareTo(b['phase']);
  });
}
