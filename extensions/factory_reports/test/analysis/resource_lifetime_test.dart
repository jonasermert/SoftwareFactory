import 'dart:async';

import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

import '../../../../examples/resource_probe/lib/resource_probe.dart';

void main() {
  test('timer and stream leaks appear before cleanup and interrupt the stable streak', () async {
    final runs = <Map<String, dynamic>>[];
    for (final leak in [false, true, false, false]) {
      final probe = ResourceProbe('search');
      final stream = StreamController<int>();
      final cancel = probe.listen(stream.stream, (_) {});
      final timer = probe.repeat(const Duration(minutes: 1), (_) {});
      if (!leak) {
        await cancel();
        await cancel();
        timer.cancel();
      }
      final open = await probe.finish();
      expect(open, leak ? ['search', 1, 1] : ['search', 0, 0]);
      expect(timer.isActive, isFalse);
      expect(stream.hasListener, isFalse);
      await stream.close();
      expect(() => probe.delay(Duration.zero, () {}), throwsStateError);
      runs.add({
        'id': 'try-${runs.length}',
        'seed': runs.length,
        'order': ['search'],
        'host': 'local',
        'platform': 'vm',
        'fixture': 'resource-probe',
        'sdk': 'dart',
        'commit': 'local',
        'results': {
          'search': open.skip(1).any((n) => n != 0) ? 'assertion' : 'passed',
        },
        'open': [open],
      });
      final report = suiteStability({
        'minimum': 2,
        'runs': runs,
        'date': '2026-12-24',
      });
      final group = report['groups'].single;
      expect(group['consecutivePasses'], runs.length == 4);
      if (runs.length > 1) {
        expect(group['unstable'], isTrue);
        expect(report['leaks'], [
          {'run': 'try-1', 'test': 'search', 'timers': 1, 'streams': 1},
        ]);
      }
    }
  });
}
