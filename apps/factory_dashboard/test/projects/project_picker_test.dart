import '../support.dart';

import 'package:factory_dashboard/projects/project_picker.dart';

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
  testDashboard('filter many projects on a phone', (tester) async {
    await tester.resize(360, 780);
    String? selected;
    await tester.show(
      TestApp(
        home: ProjectPicker(
          projects: projects,
          selected: null,
          allowAll: true,
          onChanged: (value) => selected = value,
        ),
      ),
    );
    await tester.tap(see.text('All projects (68)'));
    await tester.pump();
    await tester.enterText(see.byType(TextField), 'demo');
    await tester.submit();
    await tester.pump();
    expect(selected, isNull);
    expect(see.text('Find project'), findsOneComponent);
    await tester.enterText(see.byType(TextField), 'demobooks');
    await tester.pump();
    await tester.submit();
    await tester.pump();
    expect(selected, 'demobooks');
  });
}
