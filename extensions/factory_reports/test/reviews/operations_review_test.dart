import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

void main() {
  final cases = jsonDecode(
    File('test/fixtures/operations_review_cases.json').readAsStringSync(),
  ) as List;
  test('worker scope denies path tricks before planning a call', () {
    final record = cases.firstWhere((r) => r['name'] == 'worker_scope');
    for (final path in [
      '../out',
      'lib/../secret',
      r'lib\private',
      'lib//x',
      '/lib/x',
      'C:/lib/x',
    ]) {
      final request = jsonDecode(jsonEncode(record['input']));
      request['calls'][0]['files'] = [path];
      expect(() => workerScope(request), throwsFormatException);
    }
  });
  test(
    'private incident fields stay out of public evidence without approval',
    () {
      final data = jsonDecode(
        jsonEncode(
          cases.firstWhere(
            (r) => r['name'] == 'component_status' && r['case'] == 'gap',
          )['input'],
        ),
      );
      data['incidents'] = [
        {
          'id': 'private',
          'components': ['backend'],
          'public': 'not approved',
          'approval': {
            'reviewer': 'x',
            'confirmed': true,
            'at': 0,
            'text': 'different',
          },
        },
      ];
      expect(componentStatus(data)['public'], isEmpty);
    },
  );
}
