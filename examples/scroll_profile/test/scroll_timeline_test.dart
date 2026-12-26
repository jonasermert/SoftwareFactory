import 'dart:developer' as developer;

import 'package:factory_scroll_profile/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vm_service/vm_service_io.dart';

void main() {
  testWidgets('scroll workload bounds image retention and isolates row 24',
      (tester) async {
    final cache = PaintingBinding.instance.imageCache;
    final limit = cache.maximumSize;
    cache.clear();
    cache.maximumSize = 12;
    addTearDown(() {
      cache.clear();
      cache.maximumSize = limit;
    });
    final service = await tester.runAsync(() async {
      final uri = (await developer.Service.getInfo()).serverWebSocketUri;
      if (uri == null) return null;
      final client = await vmServiceConnectUri(uri.toString());
      await client.setVMTimelineFlags(['Dart']);
      await client.clearVMTimeline();
      return client;
    });
    if (app.slow)
      expect(service, isNotNull, reason: 'Enable --enable-vmservice');
    try {
      app.main();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey(0)));
      await tester.pumpAndSettle();
      expect(app.startup.isRunning, isFalse);
      final samples = <int>[];
      for (var step = 0; step <= 15; step++) {
        if (step > 0) {
          await tester.timedDrag(find.byType(ListView), const Offset(0, -240),
              const Duration(milliseconds: 400));
          await tester.pumpAndSettle();
        }
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pumpAndSettle();
        samples.add(cache.currentSizeBytes);
        expect(cache.currentSize, lessThanOrEqualTo(12));
        expect(
            cache.currentSizeBytes, lessThanOrEqualTo(cache.maximumSizeBytes));
      }
      print('Resident image bytes: ${samples.join(", ")}');
      expect(cache.currentSize, 12);
      expect(samples.last, greaterThan(samples.first));
      if (service != null) {
        final trace = await tester.runAsync(service.getVMTimeline);
        final events = trace!.traceEvents!
            .where((e) => e.json?["name"] == 'factory.synthetic.row.24')
            .toList();
        if (app.slow) {
          expect(events, isNotEmpty);
          final micros = events.first.json?['dur'] as int? ??
              (events.last.json!['ts'] as int) -
                  (events.first.json!['ts'] as int);
          print('Timeline row 24 in microseconds: $micros');
          expect(micros, greaterThanOrEqualTo(24000));
        } else {
          expect(events, isEmpty);
        }
      }
    } finally {
      if (service != null) await tester.runAsync(service.dispose);
    }
  });
}
