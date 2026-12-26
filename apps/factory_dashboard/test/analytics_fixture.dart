import 'dart:convert';

import 'package:factory_core/analytics_export.dart';

String sampleAnalytics({
  String unit = 'day',
  String? project,
  bool empty = false,
}) {
  Map<String, dynamic> stats(int n, int failed) => {
    'runs': n,
    'passed': n - failed,
    'failed': failed,
    'timeout': 0,
    'cancelled': 0,
    'repaired': 0,
    'blocked': 0,
    'timed': n,
    'averageSeconds': 24.5,
    'costed': n,
    'EUR': n * 120000,
    'USD': null,
    'utilization': 62.5,
    'measured': n,
  };
  final counts = [4, 8, 7, 10, 5, 12, 8, 6, 9, 13, 7, 11, 14, 6];
  final total = counts.reduce((a, b) => a + b);
  final report = {
    'unit': unit,
    'project': project,
    'asOf': '2026-12-18T12:15:00Z',
    'total': empty ? stats(0, 0) : stats(total, 10),
    'timeline': {
      for (final (i, n) in counts.indexed)
        '2026-12-${(i + 5).toString().padLeft(2, '0')}': empty
            ? stats(0, 0)
            : stats(n, [1, 3, 6, 9, 12].contains(i) ? 2 : 0),
    },
    'projects': {
      if (!empty && project != null) project: stats(total, 10),
      if (!empty && project == null) ...{
        'softwarefactory': stats(54, 4),
        'demobutton': stats(36, 4),
        'demoexpenses': stats(total - 90, 2),
      },
    },
    'workers': {if (!empty) 'qa': stats(total, 10)},
  };
  return jsonEncode({'csv': analyticsCsv(report), 'report': report});
}
