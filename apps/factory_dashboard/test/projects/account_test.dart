import '../support.dart';

import 'dart:async';
import 'dart:convert';

import 'package:factory_dashboard/dashboard.dart';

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
    testDashboard('Project controls respect permissions for $role', (t) async {
      await t.resize(1440, 1000);
      final requests = <String>[];
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
          transport: (path, body) async {
            requests.add(path);
            return snapshot({...viewer, 'role': role});
          },
        ),
      );
      await t.pump();
      await t.tap(see.text('Projects'));
      await t.pump();
      expect(see.withText(ChoiceChip, 'Repositories'), findsOneComponent);
      for (final name in [
        'Releases',
        'Setup',
        'Backups',
        'Security',
        'Monitoring',
        'Acceptance',
      ]) {
        expect(
          see.withText(ChoiceChip, name),
          role == 'admin' ? findsOneComponent : findsNothing,
          reason: name,
        );
      }
      expect(requests, isNot(contains('backups')));
    });
  }
  testDashboard('No dashboard before successful login', (t) async {
    var ok = false;
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (path, body) async {
          if (path == 'login') {
            ok = jsonDecode(body)['name'] == 'mira';
            return ok ? '{"sid":1}' : '{"error":"invalid"}';
          }
          return ok ? snapshot(viewer) : '{"error":"login"}';
        },
      ),
    );
    await t.pump();
    expect(see.text('Open board'), findsNothing);
    await t.tap(see.text('Open dashboard'));
    await t.pump();
    const message = 'Sign-in failed. Check your username and password.';
    expect(t.rolesAround(see.text(message)), contains('alert'));
    await t.enterText(see.byType(TextField).last, 'synthetic passphrase');
    await t.enterText(see.byType(TextField).first, 'mira');
    await t.tap(see.text('Open dashboard'));
    await t.pump();
    expect(see.text('Open board'), findsOneComponent);
  });
  testDashboard('GitHub sign-in shows the code and opens the board', (t) async {
    var ok = false, polls = 0;
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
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
    await t.pump();
    expect(see.byType(TextField), findsNothing);
    await t.tap(see.text('Sign in with GitHub'));
    await t.pump();
    expect(see.text('ABCD-1234'), findsOneComponent);
    expect(see.text('Open GitHub'), findsOneComponent);
    await t.pump(const Duration(seconds: 6));
    await t.pump();
    expect(see.text('ABCD-1234'), findsOneComponent);
    await t.pump(const Duration(seconds: 6));
    await t.pump();
    expect(see.text('ABCD-1234'), findsNothing);
    expect(see.text('GitHub sign-in was cancelled.'), findsOneComponent);
    await t.tap(see.text('Sign in with GitHub'));
    await t.pump();
    await t.pump(const Duration(seconds: 6));
    await t.pump();
    expect(polls, 3);
    expect(see.text('Open board'), findsOneComponent);
  });
  testDashboard('Viewer can read but cannot edit or administer', (t) async {
    await t.resize(320, 800);
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
        transport: (path, body) async => path == 'account'
            ? jsonEncode({'user': viewer, 'sessions': []})
            : snapshot(viewer),
      ),
    );
    await t.pump();
    await t.tap(see.byTooltip('My account'));
    await t.pump();
    expect(see.text('User'), findsNothing);
    expect(see.text('Audit-Log'), findsNothing);
    await t.goBack();
    await t.pump();
    await t.tap(see.text('Open board'));
    await t.pump();
    expect(see.text('New task'), findsNothing);
    await t.tap(see.text('Check'));
    await t.pump();
    expect(see.text('Commentary'), findsNothing);
    expect(see.text('Close'), findsOneComponent);
  });
  testDashboard(
    'a confirmed profile refresh survives closing the account screen',
    (t) async {
      await t.resize(1000, 900);
      final gate = Completer<void>();
      var me = {...viewer};
      var profiles = 0;
      var snapshots = 0;
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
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
      await t.pump();
      await t.tap(see.byTooltip('My account'));
      await t.pump();
      Future<void> change(String name) async {
        await t.tap(see.text('Change the display name'));
        await t.pump();
        expect(
          t.component<TextField>(see.byType(TextField)).initialValue,
          'Mira',
        );
        await t.enterText(see.byType(TextField), name);
        await t.pump();
        await t.tap(see.text('Save'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
      }

      await change('Rejected');
      await t.pump();
      expect(see.textContaining('Amendment rejected'), findsOneComponent);
      expect(see.text('Rejected'), findsNothing);
      final next = '🪴' * 60;
      await change(next);
      expect(profiles, 2);
      await t.goBack();
      await t.pump();
      expect(snapshots, 1);
      expect(see.byIcon(Icons.personOutline), findsOneComponent);
      gate.complete();
      await t.pump();
      expect(snapshots, 2);
      expect(
        t.component<Icon>(see.byIcon(Icons.personOutline)).semanticLabel,
        next,
      );
      await t.tap(see.byTooltip('My account'));
      await t.pump();
      expect(see.text(next), findsOneComponent);
    },
  );

  testDashboard('late sign out clears the board even after navigation', (
    t,
  ) async {
    final gate = Completer<void>();
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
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
    await t.pump();
    await t.tap(see.byTooltip('My account'));
    await t.pump();
    await t.tap(see.byTooltip('Sign out'));
    await t.pump();
    await t.goBack();
    await t.pump();
    gate.complete();
    await t.pump();
    expect(see.text('Username'), findsOneComponent);
    expect(see.byTooltip('My account'), findsNothing);
  });
  testDashboard('late sign out cannot end a newer board session', (t) async {
    final gate = Completer<void>();
    var newer = false;
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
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
    await t.pump();
    await t.tap(see.byTooltip('My account'));
    await t.pump();
    await t.tap(see.byTooltip('Sign out'));
    await t.pump();
    await t.goBack();
    await t.pump();
    newer = true;
    await t.pump(const Duration(seconds: 16));
    await t.pump();
    expect(
      t.component<Icon>(see.byIcon(Icons.personOutline)).semanticLabel,
      'Lee',
    );
    gate.complete();
    await t.pump();
    expect(
      t.component<Icon>(see.byIcon(Icons.personOutline)).semanticLabel,
      'Lee',
    );
    expect(see.text('Username'), findsNothing);
  });
  testDashboard('Admin changes account and revokes a session', (t) async {
    final admin = {...viewer, 'role': 'admin', 'name': 'admin'};
    final sent = <dynamic>[];
    await t.show(
      FactoryApp(
        initialUri: Uri(path: '/'),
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
    await t.pump();
    await t.tap(see.byTooltip('My account'));
    await t.pump();
    await t.tap(see.text('User'));
    await t.pump();
    await t.tap(see.text('Edit'));
    await t.pump();
    await t.tap(see.text('Active account'));
    await t.pump();
    await t.tap(see.text('Save'));
    await t.pump();
    expect(sent.last, {
      'action': 'update',
      'name': 'mira',
      'enabled': false,
      'projects': ['demo'],
      'role': 'viewer',
    });
    await t.tap(see.text('Meetings'));
    await t.pump();
    await t.tap(see.text('End of session'));
    await t.pump();
    expect(sent.last, {'action': 'revoke', 'sid': 2});
  });
}
