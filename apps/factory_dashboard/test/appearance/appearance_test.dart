import 'package:factory_dashboard/appearance/appearance.dart';
import 'package:factory_dashboard/appearance/design.dart';

import '../support.dart';

void main() {
  testDashboard('language and theme change at once and are remembered', (
    t,
  ) async {
    final written = <String>[];
    await t.show(
      FactoryAppearance(
        store: (read: () => 'de-light', write: written.add),
        child: Column(
          children: [
            const AppearanceControls(),
            Builder(builder: (context) => Text(context.tr('Tasks'))),
          ],
        ),
      ),
    );
    expect(see.text('Aufgaben'), findsOneComponent);
    await t.tap(see.text('EN'));
    expect(see.text('Tasks'), findsOneComponent);
    await t.tap(see.byKey(const ValueKey('theme-toggle')));
    expect(written, ['en-light', 'en-dark']);
  });
}
