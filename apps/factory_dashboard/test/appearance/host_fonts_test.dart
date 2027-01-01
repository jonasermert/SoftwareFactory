import 'package:factory_dashboard/appearance/design.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
    test(
      'theme and explicit text styles select the $platform font manifest',
      () {
        final original = debugDefaultTargetPlatformOverride;
        addTearDown(() => debugDefaultTargetPlatformOverride = original);
        debugDefaultTargetPlatformOverride = platform;
        final prefix = !kIsWeb && platform == TargetPlatform.windows
            ? 'packages/factory_dashboard/'
            : '';
        expect(geist(14).fontFamily, '${prefix}Geist');
        expect(geist(12, mono: true).fontFamily, '${prefix}GeistMono');
        for (final dark in [false, true]) {
          expect(
            factoryTheme(dark: dark).textTheme.bodyMedium!.fontFamily,
            '${prefix}Geist',
          );
        }
      },
    );
  }
}
