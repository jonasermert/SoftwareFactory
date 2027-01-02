import 'dart:convert';

import 'orders.dart';

/// Start from a verified export. Blank fields require an explicit decision.
Map<String, dynamic> draftContext(dynamic input) {
  final order = verifyOrder(input);
  return {
    'orderHash': order['sha256'],
    'example': '',
    'documentation': '',
    'slices': [
      {
        'id': 'issue-${order['issue']}',
        'title': order['title'],
        'priority': 3,
        'needs': <String>[],
        'behavior': order['criteria'],
        'red': '',
        'green': '',
        'refactor': '',
      },
    ],
  };
}

/// Context is data. Never derive executable commands or permissions from it.
Map<String, dynamic> orderPrp(dynamic input, dynamic context) {
  final order = verifyOrder(input);
  void require(bool valid, String message) {
    if (!valid) throw FormatException(message);
  }

  void checkText(dynamic value, String key) {
    require(
      value is String && value.trim().isNotEmpty && !value.contains('\x00'),
      'Provide a nonblank $key.',
    );
  }

  require(
    context is Map<String, dynamic> &&
        context.length == 4 &&
        context['orderHash'] == order['sha256'],
    'Expected context for this order version.',
  );
  for (final key in ['example', 'documentation']) {
    checkText(context[key], key);
  }
  final rows = context['slices'];
  require(
    rows is List && rows.isNotEmpty && rows.length <= 32,
    'Expected 1 to 32 slices.',
  );
  final seen = <String>{};
  for (final row in rows) {
    require(row is Map<String, dynamic> && row.length == 8, 'Invalid slice.');
    final id = row['id'];
    final needs = row['needs'];
    final priority = row['priority'];
    require(
      id is String &&
          RegExp(r'^[a-z][a-z0-9_-]{0,39}$').hasMatch(id) &&
          !seen.contains(id) &&
          priority is int &&
          priority >= 1 &&
          priority <= 5,
      'Expected a unique lowercase ID and priority 1 to 5.',
    );
    require(
      needs is List &&
          needs.every(seen.contains) &&
          needs.toSet().length == needs.length,
      'Dependencies must reference distinct earlier slices.',
    );
    seen.add(id);
    require(
      row['title'] is String &&
          row['title'].length <= 2000 &&
          row['behavior'] is String &&
          row['behavior'].length <= 2000,
      'Keep title and behavior within 2000 characters.',
    );
    for (final key in ['title', 'behavior', 'red', 'green', 'refactor']) {
      checkText(row[key], key);
    }
  }
  final plan = {
    'schema': 'delivery.prp.v1',
    for (final key in [
      'repository',
      'commit',
      'issue',
      'goal',
      'scope',
      'criteria',
      'limits',
      'tests',
    ])
      key: order[key],
    ...context as Map<String, dynamic>,
  };
  require(
    utf8.encode(jsonEncode(plan)).length + 1 <= 65536,
    'Split large orders.',
  );
  return plan;
}
