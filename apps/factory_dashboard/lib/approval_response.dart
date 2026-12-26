import 'package:factory_core/orders.dart';

typedef _Row = Map<String, dynamic>;

Never _invalid() => throw const FormatException('Inconsistent approval queue');

bool _strings(Object? rows) => rows is List && rows.every((s) => s is String);
final _token = RegExp(r'^[0-9a-f]{64}$');

/// Validate before creating any decision controls. The server still checks
/// identity, project membership, current checkout and token on each write.
List<_Row> approvalItems(Map response, {String? account}) {
  final items = response['items'];
  if (response.containsKey('error') || items is! List) _invalid();
  final tokens = <String>{};
  final tasks = <int>{};
  for (final item in items) {
    if (item is! _Row) _invalid();
    final doc = verifyOrder(item['document']);
    final stage = item['stage'];
    final token = item['token'];
    final history = item['history'];
    final changes = item['changes'];
    final quality = item['quality'] ?? const [];
    if (!tasks.add(doc['taskId']) ||
        token is! String ||
        !_token.hasMatch(token) ||
        !tokens.add(token) ||
        !const {'spec', 'review'}.contains(stage) ||
        item['canDecide'] is! bool ||
        !_strings(item['blocked']) ||
        !_strings(item['pending']) ||
        changes is! List ||
        changes.any((row) => row is! _Row || row['label'] is! String) ||
        quality is! List ||
        quality.any(
          (row) =>
              row is! _Row ||
              row['head'] != doc['commit'] ||
              row['url'] is! String ||
              !row['url'].startsWith(
                'https://github.com/${doc["repository"]}/pull/',
              ) ||
              !_strings(row['lines']),
        ) ||
        history is! List) {
      _invalid();
    }

    final current = <String, String>{};
    for (final decision in history) {
      if (decision is! _Row ||
          decision['task'] != doc['taskId'] ||
          decision['version'] is! int ||
          decision['version'] < 1 ||
          decision['version'] > doc['version'] ||
          decision['reason'] is! String ||
          decision['evidence'] is! String) {
        _invalid();
      }
      if (decision['version'] != doc['version']) continue;
      final step = decision['stage'];
      if (decision['head'] != doc['commit'] ||
          decision['sha'] != doc['sha256'] ||
          !const {'spec', 'review'}.contains(step) ||
          current.containsKey(step) ||
          decision['reason'].trim().isEmpty ||
          step == 'review' &&
              decision['verdict'] == 'approve' &&
              decision['evidence'].trim().isEmpty ||
          !const {'approve', 'revise', 'stop'}.contains(decision['verdict'])) {
        _invalid();
      }
      current[step] = decision['verdict'];
    }
    final expectedStage = current['spec'] == 'approve' ? 'review' : 'spec';
    final status = item['blocked'].isNotEmpty
        ? 'stale'
        : current[stage] ?? 'pending';
    if (stage != expectedStage ||
        stage == 'spec' && current.containsKey('review') ||
        item['status'] != status) {
      _invalid();
    }
    if (item['canDecide'] == true &&
        (status != 'pending' ||
            item['author'] is! String ||
            item['author'].trim().isEmpty ||
            item['author'] == account)) {
      _invalid();
    }
  }
  return items.cast<_Row>();
}
