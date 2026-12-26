"""Unit, widget and integration fixtures for the optional Notes application."""
from .starter_routing import dependencies,write
from .common import require


def install(root,plan):
    require(set(plan["features"]) & {"routing","offline"},"For the Notes tests, select routing or offline.")
    dependencies(root,"dev_dependencies",{"integration_test":{"sdk":"flutter"}})
    write(root,{"test/repository_test.dart":UNIT.replace("APP_PACKAGE",plan["package"]),
                "integration_test/start_test.dart":START.replace("APP_PACKAGE",plan["package"])})
    with (root/"README.md").open("a",encoding="utf-8") as out:
        out.write("\nRun `flutter test integration_test/start_test.dart -d DEVICE` on a test device. "
                  "Use `flutter test --dart-define=SIMULATE_LOSS=true test/repository_test.dart` "
                  "for a deliberate failing example. Remove the flag for the normal run.\n")


UNIT="""import 'package:APP_PACKAGE/notes/repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _LosesUpdates extends MemoryNotes {
  @override
  Future<void> save(String text) async {}
}

void main() {
  test('a second save replaces the first note', () async {
    const simulateLoss = bool.fromEnvironment('SIMULATE_LOSS');
    final NotesRepository notes = simulateLoss ? _LosesUpdates() : MemoryNotes();
    await notes.save('First');
    await notes.save('Second');
    expect(await notes.read(), 'Second');
  });
}
"""

START="""import 'package:APP_PACKAGE/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('launch and open the editor', (tester) async {
    app.main();
    await tester.pumpAndSettle();
    expect(find.text('Open note'), findsOneWidget);
    await tester.tap(find.text('Open note'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
  });
}
"""
