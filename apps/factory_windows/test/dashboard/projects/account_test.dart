import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsRole;

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const viewer = {
  'display': 'Mira',
  'name': 'mira',
  'role': 'viewer',
  'projects': ['demo'],
  'sid': 1,
  'enabled': true,
};
String snapshot(Map user) => jsonEncode({
  'user': user,
  'projects': [
    {'key': 'demo', 'type': 'flutter-app', 'repository': 'demo/sample'},
  ],
  'agents': [],
  'runs': [],
  'tasks': [
    {
      'id': 1,
      'project': 'demo',
      'state': 'todo',
      'title': 'Check',
      'description': 'Details',
    },
  ],
});

void main() {
  for (final role in ['admin', 'viewer']) {
    testWidgets('Project controls respect permissions for $role', (t) async {
      await t.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final requests = <String>[];
      await t.pumpWidget(
        FactoryApp(
          desktopSetup: !kIsWeb,
          transport: (path, body) async {
            requests.add(path);
            return snapshot({...viewer, 'role': role});
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Projects'));
      await t.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'Repositories'), findsOneWidget);
      for (final name in [
        'Releases',
        'Setup',
        'Backups',
        'Security',
        'Monitoring',
        if (kIsWeb) 'Acceptance',
      ]) {
        expect(
          find.widgetWithText(ChoiceChip, name),
          role == 'admin' ? findsOneWidget : findsNothing,
          reason: name,
        );
      }
      expect(requests, isNot(contains('backups')));
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('No dashboard before successful login', (t) async {
    var ok = false;
    await t.pumpWidget(
      FactoryApp(
        transport: (path, body) async {
          if (path == 'login') {
            ok = jsonDecode(body)['name'] == 'mira';
            return ok ? '{"sid":1}' : '{"error":"invalid"}';
          }
          return ok ? snapshot(viewer) : '{"error":"login"}';
        },
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Open board'), findsNothing);
    await t.tap(find.text('Open dashboard'));
    await t.pumpAndSettle();
    const message = 'Sign-in failed. Check your username and password.';
    expect(
      t.getSemantics(find.text(message)),
      matchesSemantics(
        label: message,
        role: kIsWeb ? SemanticsRole.alert : SemanticsRole.none,
        isLiveRegion: !kIsWeb,
      ),
    );
    List<Object?> finishes() => t.testTextInput.log
        .where((m) => m.method == 'TextInput.finishAutofillContext')
        .map((m) => m.arguments)
        .toList();
    expect(finishes(), isEmpty);
    await t.enterText(find.byType(TextField).last, 'synthetic passphrase');
    await t.enterText(find.byType(TextField).first, 'mira');
    await t.tap(find.text('Open dashboard'));
    await t.pumpAndSettle();
    expect(finishes().where((save) => save == true), hasLength(1));
    expect(finishes().last, false);
    expect(find.text('Open board'), findsOneWidget);
  });
  testWidgets('GitHub sign-in shows the code and opens the board', (t) async {
    var ok = false, polls = 0;
    await t.pumpWidget(
      FactoryApp(
        transport: (path, body) async {
          if (path == 'login') {
            final data = jsonDecode(body);
            if (data['action'] == 'begin')
              return '{"flow":"one","code":"ABCD-1234","interval":5}';
            expect(data, {'action': 'poll', 'flow': 'one'});
            polls++;
            if (polls == 1) return '{"pending":true,"interval":5}';
            if (polls == 2) return '{"error":"github-denied"}';
            ok = true;
            return '{"sid":1}';
          }
          return ok ? snapshot(viewer) : '{"error":"setup","signIn":"github"}';
        },
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.text('Sign in with GitHub'));
    await t.pumpAndSettle();
    expect(find.text('ABCD-1234'), findsOneWidget);
    expect(find.text('Open GitHub'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(find.text('ABCD-1234'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(find.text('ABCD-1234'), findsNothing);
    expect(find.text('GitHub sign-in was cancelled.'), findsOneWidget);
    await t.tap(find.text('Sign in with GitHub'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(polls, 3);
    expect(find.text('Open board'), findsOneWidget);
  });
  testWidgets('Viewer can read but cannot edit or administer', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      FactoryApp(
        transport: (path, body) async => path == 'account'
            ? jsonEncode({'user': viewer, 'sessions': []})
            : snapshot(viewer),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('My account'));
    await t.pumpAndSettle();
    expect(find.text('User'), findsNothing);
    expect(find.text('Audit-Log'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Open board'));
    await t.pumpAndSettle();
    expect(find.text('New task'), findsNothing);
    await t.ensureVisible(find.text('Check'));
    await t.tap(find.text('Check'));
    await t.pumpAndSettle();
    expect(find.text('Commentary'), findsNothing);
    expect(find.text('Close'), findsOneWidget);
  });
  testWidgets(
    'a confirmed profile refresh survives closing the account screen',
    (t) async {
      await t.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final gate = Completer<void>();
      var me = {...viewer};
      var profiles = 0;
      var snapshots = 0;
      await t.pumpWidget(
        FactoryApp(
          transport: (path, body) async {
            if (path == 'snapshot') {
              snapshots++;
              return snapshot(me);
            }
            final data = jsonDecode(body);
            if (data['action'] == 'profile') {
              profiles++;
              if (profiles == 1) return '{"error":"Profile rejected"}';
              await gate.future;
              me = {...me, 'display': data['display']};
            }
            return jsonEncode({'user': me, 'sessions': []});
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('My account'));
      await t.pumpAndSettle();
      Future<void> change(String name) async {
        await t.tap(find.text('Change the display name'));
        await t.pumpAndSettle();
        expect(
          t.widget<TextFormField>(find.byType(TextFormField)).initialValue,
          'Mira',
        );
        await t.enterText(find.byType(TextFormField), name);
        await t.pumpAndSettle();
        await t.tap(find.text('Save'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
      }

      await change('Rejected');
      await t.pumpAndSettle();
      expect(find.textContaining('Amendment rejected'), findsOneWidget);
      expect(find.text('Rejected'), findsNothing);
      final next = '🪴' * 60;
      await change(next);
      expect(profiles, 2);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(snapshots, 1);
      expect(find.byIcon(Icons.person_outline), findsOneWidget);
      gate.complete();
      await t.pumpAndSettle();
      expect(snapshots, 2);
      expect(
        t.widget<Icon>(find.byIcon(Icons.person_outline)).semanticLabel,
        next,
      );
      await t.tap(find.byTooltip('My account'));
      await t.pumpAndSettle();
      expect(find.text(next), findsOneWidget);
    },
  );

  testWidgets('late sign out clears the board even after navigation', (
    t,
  ) async {
    final gate = Completer<void>();
    await t.pumpWidget(
      FactoryApp(
        transport: (path, body) async {
          if (path == 'snapshot') return snapshot(viewer);
          if (jsonDecode(body)['action'] == 'logout') {
            await gate.future;
            return '{"signedOut":true}';
          }
          return jsonEncode({'user': viewer, 'sessions': []});
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('My account'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Sign out'));
    await t.pump();
    await t.pageBack();
    await t.pumpAndSettle();
    gate.complete();
    await t.pumpAndSettle();
    expect(find.text('Username'), findsOneWidget);
    expect(find.byTooltip('My account'), findsNothing);
  });
  testWidgets('late sign out cannot end a newer board session', (t) async {
    final gate = Completer<void>();
    var newer = false;
    await t.pumpWidget(
      FactoryApp(
        transport: (path, body) async {
          if (path == 'snapshot') {
            return snapshot(
              newer
                  ? {...viewer, 'name': 'lee', 'display': 'Lee', 'sid': 2}
                  : viewer,
            );
          }
          if (jsonDecode(body)['action'] == 'logout') {
            await gate.future;
            return '{"signedOut":true}';
          }
          return jsonEncode({'user': viewer, 'sessions': []});
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('My account'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Sign out'));
    await t.pump();
    await t.pageBack();
    await t.pumpAndSettle();
    newer = true;
    await t.pump(const Duration(seconds: 16));
    await t.pumpAndSettle();
    expect(
      t.widget<Icon>(find.byIcon(Icons.person_outline)).semanticLabel,
      'Lee',
    );
    gate.complete();
    await t.pumpAndSettle();
    expect(
      t.widget<Icon>(find.byIcon(Icons.person_outline)).semanticLabel,
      'Lee',
    );
    expect(find.text('Username'), findsNothing);
  });
  testWidgets('Admin changes account and revokes a session', (t) async {
    final admin = {...viewer, 'role': 'admin', 'name': 'admin'};
    final sent = <dynamic>[];
    await t.pumpWidget(
      FactoryApp(
        transport: (path, body) async {
          if (path != 'account') return snapshot(admin);
          sent.add(jsonDecode(body));
          return jsonEncode({
            'user': admin,
            'users': [admin, viewer],
            'sessions': [
              {'id': 2, 'name': 'mira', 'created': 1, 'expires': 2},
            ],
            'audit': [],
          });
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('My account'));
    await t.pumpAndSettle();
    await t.tap(find.text('User'));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    await t.tap(find.text('Active account'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(sent.last, {
      'action': 'update',
      'name': 'mira',
      'enabled': false,
      'projects': ['demo'],
      'role': 'viewer',
    });
    await t.tap(find.text('Meetings'));
    await t.pumpAndSettle();
    await t.tap(find.text('End of session'));
    await t.pumpAndSettle();
    expect(sent.last, {'action': 'revoke', 'sid': 2});
  });
}
