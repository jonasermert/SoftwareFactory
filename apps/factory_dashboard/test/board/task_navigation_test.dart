import '../support.dart';

import 'package:jaspr_test/jaspr_test.dart' as plain show find;

import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';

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

  Future<void> wide(Tester t) async {
    await t.resize(1440, 940);
  }

  final editor = see.byKey(const ValueKey('task-title'));

  testDashboard(
    'cold entry and reload resolve an allowed task from the snapshot only',
    (t) async {
      await wide(t);
      for (final id in [42, 42, 99]) {
        await t.show(
          FactoryApp(
            key: UniqueKey(),
            initialUri: Uri.parse('/tasks/$id'),
            transport: fixture,
          ),
        );
        await t.pump();
        if (id == 42) {
          expect(editor, findsOneComponent);
          expect(
            t.component<TextField>(editor).initialValue,
            'Prepare for release',
          );
          await t.goBack();
          await t.pump();
          expect(editor, findsNothing);
          expect(see.text('Search cards'), findsOneComponent);
        } else {
          expect(editor, findsNothing);
          expect(see.text('Open board'), findsOneComponent);
        }
      }
    },
  );

  testDashboard(
    'the platform back button unwinds project tabs before leaving projects',
    (t) async {
      await wide(t);
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
          transport: (p, b) async =>
              p == 'pilots' ? pilotSnapshot : await fixture(p, b),
        ),
      );
      await t.pump();
      await t.tap(see.text('Projects').first);
      await t.pump();
      await t.tap(see.withText(ChoiceChip, 'Pilots'));
      await t.pump();
      expect(
        t.component<ChoiceChip>(see.withText(ChoiceChip, 'Pilots')).selected,
        isTrue,
      );
      await t.goBack();
      await t.pump();
      expect(
        t
            .component<ChoiceChip>(see.withText(ChoiceChip, 'Repositories'))
            .selected,
        isTrue,
      );
      await t.goBack();
      await t.pump();
      expect(see.text('Open board'), findsOneComponent);
    },
  );

  testDashboard(
    'a signed-out route cannot reveal the editor or resurrect it in another session',
    (t) async {
      await wide(t);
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
        await t.enterText(see.byType(TextField).first, 'tester');
        await t.enterText(see.byType(TextField).last, 'test password only');
        await t.tap(see.text('Open dashboard'));
        await t.pump();
      }

      await t.show(
        FactoryApp(initialUri: Uri.parse('/tasks/42'), transport: transport),
      );
      await t.pump();
      expect(see.text('Sign in'), findsOneComponent);
      expect(editor, findsNothing);
      await login();
      expect(editor, findsOneComponent);
      await t.goBack();
      await t.pump();
      await t.tap(see.byTooltip('My account'));
      await t.pump();
      await t.tap(see.byTooltip('Sign out'));
      await t.pump();
      expect(signedIn, isFalse);
      expect(see.text('Sign in'), findsOneComponent);
      expect(plain.find.text('Prepare for release'), findsNothing);
      await login();
      expect(see.text('Open board'), findsOneComponent);
      expect(editor, findsNothing);
    },
  );
}
