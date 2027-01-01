import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

void main() {
  final cases = jsonDecode(
    File('test/fixtures/test_review_cases.json').readAsStringSync(),
  ) as List;
  test(
    'rollback requires the prior reader, ordered steps and the stopped group',
    () {
      final fixture = cases.firstWhere(
        (r) => r['name'] == 'staged_distribution' && r['case'] == 'stop',
      );
      final data = jsonDecode(jsonEncode(fixture['input']));
      data['platforms'] = ['ios', 'web'];
      data['rehearsal'] = [
        for (final action in ['pause', 'verify-reader', 'restore', 'smoke'])
          {'action': action, 'ok': true, 'group': 'pilot', 'build': 'v1'},
      ];
      final report = stagedDistribution(data);
      expect(report['instructions']['ios']['install'], contains('TestFlight'));
      expect(
        report['instructions']['web'],
        isNot(report['instructions']['ios']),
      );
      expect(report['rehearsal']['pending'], isEmpty);
      expect(report['release'], isNull);
      data['rehearsal'][2]['build'] = 'other';
      expect(stagedDistribution(data)['rehearsal']['pending'], [
        'restore',
        'smoke',
      ]);
      data['reader']['opened'] = false;
      expect(stagedDistribution(data)['rehearsal']['completed'], ['pause']);
      data['platforms'] = ['unknown'];
      expect(() => stagedDistribution(data), throwsFormatException);
    },
  );

  test('test_flutter_selection.test_outside rejects absolute LCOV outside the project', () {
    final data = jsonDecode(
      jsonEncode(
        cases.firstWhere(
          (r) => r['name'] == 'flutter_selection' && r['case'] == 'miss',
        )['input'],
      ),
    );
    data['coverage']['0:1'] = 'SF:/outside/file\nDA:1,1';
    expect(() => flutterSelection(data), throwsFormatException);
  });

  test('matches windows paths lexically and refuses LCOV traversal', () {
    final fixture = cases.firstWhere(
      (r) => r['name'] == 'flutter_selection' && r['reject'] != true,
    );
    final data = jsonDecode(jsonEncode(fixture['input']));
    data['root'] = r'C:\work';
    data['coverage'] = {
      for (final key in data['coverage'].keys)
        key: 'SF:C:\\work\\lib\\x.dart\nDA:1,1\nend_of_record',
    };
    data['changed'] = ['lib/x.dart'];
    expect(flutterSelection(data)['coverage'].values.first, ['lib/x.dart']);
    data['changed'] = [r'C:\work\..\other'];
    expect(() => flutterSelection(data), throwsFormatException);
  });
}
