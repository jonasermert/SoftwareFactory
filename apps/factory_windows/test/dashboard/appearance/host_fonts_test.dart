import 'package:factory_windows/dashboard/appearance/design.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('theme and explicit text styles use the bundled font families', () {
    expect(geist(14).fontFamily, 'Geist');
    expect(geist(12, mono: true).fontFamily, 'GeistMono');
    for (final dark in [false, true]) {
      expect(
        factoryTheme(dark: dark).textTheme.bodyMedium!.fontFamily,
        'Geist',
      );
    }
  });
}
