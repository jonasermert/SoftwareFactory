import 'package:factory_scroll_profile/main.dart' as app;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('scroll the same list with a fixed number of gestures',
      (tester) async {
    app.main();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(0)));
    await tester.pumpAndSettle();
    expect(app.startup.isRunning, isFalse);
    final cache = PaintingBinding.instance.imageCache;
    final samples = <int>[cache.currentSizeBytes];
    await binding.traceAction(() async {
      for (var step = 0; step < 15; step++) {
        await tester.timedDrag(
          find.byType(ListView),
          const Offset(0, -240),
          const Duration(milliseconds: 400),
        );
        await tester.pumpAndSettle();
        samples.add(cache.currentSizeBytes);
      }
    }, reportKey: 'scrollTimeline');
    expect(samples, hasLength(16));
    binding.reportData ??= <String, dynamic>{};
    binding.reportData!['scrollSummary'] = {
      'firstTapMs': app.startup.elapsedMilliseconds,
      'cacheBytes': samples,
      'injectedDelay': app.slow,
    };
  });
}
