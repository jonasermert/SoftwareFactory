import '../support.dart';

import 'package:factory_dashboard/platform/release_links.dart';

import 'package:factory_dashboard/platform/no_browser.dart';
import 'package:factory_dashboard/quality/flutter_bench.dart';

import 'checks_test.dart' show start, sample;

Future<void> setup(Tester t) async {
  await t.resize(1100, 900);
}

void main() {
  testDashboard(
    'Bench filters models, ranks by cost and only opens fixed Flutter links',
    (t) async {
      await setup(t);
      String? url;
      launchLink = (s) => url = s;
      addTearDown(() => launchLink = null);
      await t.show(TestApp(home: FlutterBench()));
      await t.pump();
      expect(see.textContaining('22 OF 22'), findsOneComponent);
      await t.tap(see.withText(ChoiceChip, 'Costs'));
      await t.pump();
      final order = t.texts();
      expect(
        order.indexOf('GPT-6 Luna medium'),
        lessThan(order.indexOf('GPT-6 Luna max')),
      );
      await t.enterText(see.byType(TextField), 'Astra');
      await t.pump();
      expect(see.textContaining('2 OF 22'), findsOneComponent);
      await t.tap(see.text('Methodology'));
      expect(url, 'https://flutter.dev/flutterbench/methodology');
      expect(allowedGithubLink(url!), isTrue);
      expect(allowedGithubLink('$url?redirect=example.com'), isFalse);
      await t.resize(380, 740);
      await t.pump();
    },
  );
  testDashboard('repair preview can be dismissed, applied and undone', (
    t,
  ) async {
    await setup(t);
    final calls = <Map>[];
    bool applied = false;
    await start(t, (p) async {
      calls.add(p);
      switch (p['action']) {
        case 'repairPreview':
          return {
            'file': 'lib/meal_plan.dart',
            'line': 42,
            'mode': 'test',
            'context': '  40  int totalMeals(List<Meal> meals) {\n  41    final saved = meals.where((meal) => meal.saved);\n  42    return saved.length - 1;\n  43  }',
            'changes': '-  return saved.length;\n+  return saved.length - 1;',
            'baseline': {'commit': 'aa123456789', 'changes': 0},
            'proposals': [
              {
                'label': 'Line from the previous commit',
                'token': 'proposal',
                'before': '  return saved.length - 1;',
                'after': '  return saved.length;',
              },
            ],
          };
        case 'repairApply':
          applied = true;
          return {'applied': true, 'started': true};
        case 'repairUndo':
          applied = false;
          return {'undone': true};
      }
      if (applied)
        return {
          'history': [sample],
          'undo': {
            'id': 'undo',
            'directory': sample['directory'],
            'file': 'lib/meal_plan.dart',
            'line': 42,
          },
        };
      return {
        'history': [
          {...sample, 'status': 'failed', 'code': 1},
        ],
        'diagnosis': {
          'id': 'demo',
          'findings': [
            {
              'category': 'Expectations injured',
              'title': 'Counting stored meals',
              'hint': 'Check the calculation in the application code.',
              'locations': [
                {'file': 'lib/meal_plan.dart', 'line': 42, 'column': 5},
              ],
            },
          ],
        },
      };
    });
    Future<void> tap(String value) async {
      await t.tap(see.text(value));
      await t.pump();
    }

    await tap('Checking for repairs');
    await tap('Changes since aa123456');
    expect(see.textContaining('-  return saved.length;'), findsOneComponent);
    await t.tap(see.byTooltip('Close').last);
    await t.pump();
    expect(calls.last['action'], 'repairPreview');
    await tap('Checking for repairs');
    await tap('Apply and check');
    expect(calls[calls.length - 2]['token'], 'proposal');
    await tap('Repair reversed');
    await tap('Reset');
    expect(calls[calls.length - 2]['token'], 'undo');
    expect(see.text('Reset repairs.'), findsOneComponent);
  });
}
