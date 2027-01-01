import 'dart:convert';

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/pilot_fixture.dart';
import '../quality/preview_test.dart' show fixture, demoUser;

void main() {
  test('only canonical numeric task links are accepted', () {
    expect(taskEntry(Uri.parse('/tasks/42')), 42);
    for (final path in [
      '/tasks/0',
      '/tasks/042',
      '/tasks/42/edit',
      '/tasks/-1',
      '/tasks/42?project=other',
      '/tasks/42#editor',
      '/tasks/9999999999999999',
    ]) {
      expect(taskEntry(Uri.parse(path)), isNull, reason: path);
    }
  });

  void wide(WidgetTester t) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 940);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  final editor = find.byKey(const ValueKey('task-title'));

  testWidgets(
    'cold entry and reload resolve an allowed task from the snapshot only',
    (t) async {
      wide(t);
      for (final id in [42, 42, 99]) {
        await t.pumpWidget(
          FactoryApp(
            key: UniqueKey(),
            initialUri: Uri.parse('/tasks/$id'),
            transport: fixture,
          ),
        );
        await t.pumpAndSettle();
        if (id == 42) {
          expect(editor, findsOneWidget);
          expect(
            t.widget<TextFormField>(editor).initialValue,
            'Prepare for release',
          );
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(editor, findsNothing);
          expect(find.text('Search cards'), findsOneWidget);
        } else {
          expect(editor, findsNothing);
          expect(find.text('Open board'), findsOneWidget);
        }
      }
    },
  );

  testWidgets(
    'the platform back button unwinds project tabs before leaving projects',
    (t) async {
      wide(t);
      await t.pumpWidget(
        FactoryApp(
          transport: (p, b) async =>
              p == 'pilots' ? pilotSnapshot : await fixture(p, b),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Projects').first);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ChoiceChip, 'Pilots'));
      await t.pumpAndSettle();
      expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pilots'))
            .selected,
        isTrue,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Repositories'))
            .selected,
        isTrue,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Open board'), findsOneWidget);
    },
  );

  testWidgets(
    'a signed-out route cannot reveal the editor or resurrect it in another session',
    (t) async {
      wide(t);
      var signedIn = false;
      var session = 0;
      Future<String> transport(String path, String body) async {
        if (path == 'login') {
          signedIn = true;
          session++;
          return jsonEncode({'sid': session});
        }
        if (path == 'account') {
          if (jsonDecode(body)['action'] == 'logout') {
            signedIn = false;
            return '{"signedOut":true}';
          }
          return jsonEncode({
            'user': {...demoUser, 'sid': session},
            'sessions': [],
            'accounts': [],
            'audit': [],
          });
        }
        if (!signedIn) return '{"error":"login"}';
        final board = jsonDecode(await fixture(path, body));
        board['user']['sid'] = session;
        return jsonEncode(board);
      }

      Future<void> login() async {
        await t.enterText(find.byType(TextField).first, 'tester');
        await t.enterText(find.byType(TextField).last, 'test password only');
        await t.tap(find.text('Open dashboard'));
        await t.pumpAndSettle();
      }

      await t.pumpWidget(
        FactoryApp(initialUri: Uri.parse('/tasks/42'), transport: transport),
      );
      await t.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);
      expect(editor, findsNothing);
      await login();
      expect(editor, findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('My account'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Sign out'));
      await t.pumpAndSettle();
      expect(signedIn, isFalse);
      expect(find.text('Sign in'), findsOneWidget);
      expect(
        find.text('Prepare for release', skipOffstage: false),
        findsNothing,
      );
      await login();
      expect(find.text('Open board'), findsOneWidget);
      expect(editor, findsNothing);
    },
  );
}
