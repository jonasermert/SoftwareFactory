import '../support.dart';

import 'package:factory_dashboard/platform/release_links.dart';

import 'dart:convert';

import 'package:factory_dashboard/projects/github_sync.dart';
import 'package:factory_dashboard/dashboard.dart';

import '../quality/preview_test.dart' show fixture;

void main() {
  final calls = <String>[];
  setUp(() => calls.clear());
  final status = {
    'mode': 'cli',
    'auto': true,
    'running': false,
    'history': [
      {
        'time': '2026-12-18T14:10:00+00:00',
        'status': 'ok',
        'active': 67,
        'scanned': 214,
        'added': 1,
        'missing': 0,
        'renamed': 1,
        'skipped': 0,
        'changes': ['+ sample_apps/Demo', 'sample_apps/Alt → sample_apps/Neu'],
      },
      {
        'time': '2026-12-17T10:15:00+00:00',
        'status': 'ok',
        'active': 66,
        'scanned': 213,
        'added': 0,
        'missing': 0,
        'renamed': 0,
        'skipped': 0,
        'changes': [],
      },
    ],
  };
  testDashboard(
    'browser sign-in displays only user code and opens the fixed GitHub URL',
    (t) async {
      String? url;
      await t.show(
        TestApp(
          home: ScrollArea(
            child: GithubSync(
              open: (value) => url = value,
              onUpdated: () async {},
              request: (path, body) async {
                final action = jsonDecode(body)['action'];
                calls.add(action);
                return action == 'begin'
                    ? '{"code":"ABCD-EFGH","interval":5}'
                    : '{"mode":"off"}';
              },
            ),
          ),
        ),
      );
      await t.pump();
      await t.tap(
        see.textContaining('Sign in through the browser with your GitHub app'),
      );
      await t.pump();
      await t.enterText(see.byType(TextField), 'Iv1.demoapp');
      await t.tap(see.text('Start device sign-in'));
      await t.pump();
      expect(url, 'https://github.com/login/device');
      expect(allowedGithubLink(url!), isTrue);
      expect(allowedGithubLink('$url?redirect=example.org'), isFalse);
      expect(see.text('ABCD-EFGH'), findsOneComponent);
      await t.tap(see.text('Cancel sign-in'));
      await t.pump();
      await t.pump(const Duration(seconds: 7));
      expect(calls, ['status', 'begin', 'cancel']);
    },
  );
  testDashboard(
    'manual sync updates dashboard once after background completion',
    (t) async {
      var updated = 0;
      await t.show(
        TestApp(
          home: ScrollArea(
            child: GithubSync(
              onUpdated: () async {
                updated++;
              },
              request: (path, body) async {
                final action = jsonDecode(body)['action'];
                calls.add(action);
                if (action == 'sync')
                  return jsonEncode({
                    ...status,
                    'running': true,
                    'current': 8,
                    'total': 10,
                  });
                return jsonEncode(status);
              },
            ),
          ),
        ),
      );
      await t.pump();
      await t.tap(see.text('Now synchronize'));
      await t.pump(const Duration(milliseconds: 200));
      expect(see.textContaining('8 of 10'), findsOneComponent);
      await t.pump(const Duration(seconds: 3));
      await t.pump();
      expect(updated, 1);
      expect(calls, ['status', 'sync', 'status']);
    },
  );
  for (final role in ['admin', 'viewer']) {
    testDashboard('catalog tab for $role', (t) async {
      await t.resize(1360, 860);
      final data = jsonDecode(await fixture('snapshot', ''));
      data['user']['role'] = role;
      if (role == 'admin') data['signIn'] = 'github';
      await t.show(
        FactoryApp(
          initialUri: Uri(path: '/'),
          transport: (path, body) async => jsonEncode(switch (path) {
            'catalog' => status,
            _ => data,
          }),
        ),
      );
      await t.pump();
      await t.tap(see.text('Projects'));
      await t.pump();
      if (role == 'viewer') {
        expect(see.text('GitHub-Sync'), findsNothing);
        return;
      }
      await t.tap(see.text('GitHub-Sync'));
      await t.pump();
      expect(see.textContaining('67 Flutter'), findsOneComponent);
    });
  }
}
