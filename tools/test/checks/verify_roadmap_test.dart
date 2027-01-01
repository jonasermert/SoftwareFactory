import 'dart:io';

import 'package:test/test.dart';

import '../../checks/verify_roadmap.dart';

void main() {
  test('both suites run after a failure and success requires both', () async {
    for (final first in [-1, 0, 1]) {
      for (final second in [0, 1]) {
        final calls = <String>[];
        final status = await verifyRoadmap((member, files) async {
          calls.add(member);
          if (member == 'packages/factory_server') {
            expect(
              files,
              containsAll([
                'test/operations/operations_contract_test.dart',
                'test/operations/extensions_test.dart',
                'test/board/orders_test.dart',
              ]),
            );
            if (first < 0) throw const ProcessException('dart', []);
            return first;
          }
          expect(files, ['test/analysis/reports_test.dart']);
          return second;
        });
        expect(calls, [
          'packages/factory_server',
          'extensions/factory_reports',
        ]);
        expect(status, first == 0 && second == 0 ? 0 : 1);
      }
    }
  });
}
