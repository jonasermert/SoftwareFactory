import 'package:factory_windows/dashboard/projects/project_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final projects = [
    for (var i = 0; i < 65; i++)
      {'key': 'demo-$i', 'repository': 'sample_apps/demo-$i'},
    {'key': 'demonested', 'repository': 'sample_apps/Nested-Medi-Center'},
    {
      'key': 'demomeals',
      'name': 'demo_meals',
      'repository': 'sample_apps/demomeals',
    },
    {'key': 'demobooks', 'repository': 'sample_apps/demobooks'},
  ];
  test('search supports partial names and separators', () {
    expect(matchingProjects(projects, 'demo meals').single['key'], 'demomeals');
    expect(
      matchingProjects(projects, 'MEDI-CENTER').single['key'],
      'demonested',
    );
    expect(matchingProjects(projects, 'demobooks').single['key'], 'demobooks');
    expect(matchingProjects(projects, 'not-found'), isEmpty);
  });
  testWidgets('filter many projects on a phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectPicker(
            projects: projects,
            selected: null,
            allowAll: true,
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );
    await tester.tap(find.text('All projects (68)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'demo');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('Find project'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'demobooks');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(selected, 'demobooks');
  });
}
