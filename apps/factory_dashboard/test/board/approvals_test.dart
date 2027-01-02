import '../support.dart';

import 'dart:convert';

import 'package:factory_core/orders.dart';
import 'package:factory_dashboard/board/approvals.dart';

Map<String, dynamic> review(bool can) {
  final doc = {
    'schema': orderSchema,
    'repository': 'sample_apps/demo',
    'project': 'demo',
    'taskId': 2,
    'title': 'Login',
    'version': 1,
    'issue': '84',
    'taskRevision': 3,
    'commit': 'b' * 40,
    'scope': 'Login',
    'criteria': 'OK',
    'goal': 'Sign in',
    'limits': 'Local',
    'tests': 'Unit',
  };
  final digest = orderHash(doc);
  return {
    'token': 'a' * 64,
    'stage': 'review',
    'status': 'pending',
    'canDecide': can,
    'author': 'alice',
    'document': {...doc, 'sha256': digest},
    'blocked': [],
    'history': [
      {
        'task': 2,
        'version': 1,
        'stage': 'spec',
        'verdict': 'approve',
        'sha': digest,
        'head': doc['commit'],
        'actor': 'reviewer',
        'created': '2026-01-01 10:00:00',
        'reason': 'Scoped',
        'evidence': '',
      },
    ],
    'pending': ['Unit tests'],
    'changes': [],
  };
}

void main() {
  testDashboard(
    'a changed order or inconsistent permission cannot become actionable',
    (t) async {
      await t.resize(430, 900);
      final calls = <String>[];
      final row = review(true);
      final replies = [
        for (final patch in [
          {
            'document': {...row['document'], 'scope': 'Changed'},
          },
          {
            'blocked': ['Changed commit'],
          },
          {'status': 'stale'},
          {'status': 'approve', 'canDecide': false},
          {
            'status': 'approve',
            'canDecide': false,
            'history': [
              ...row['history'],
              {...row['history'].first, 'stage': 'review', 'evidence': ' '},
            ],
          },
          {
            'quality': [
              {
                'head': 'c' * 40,
                'url': 'https://github.com/sample_apps/demo/pull/42',
                'lines': [],
              },
            ],
          },
          {'author': 'reviewer'},
          {'stage': 'unknown'},
          {'history': []},
          {
            'history': [
              {...row['history'].first, 'head': 'c' * 40},
            ],
          },
          {'token': 'short'},
        ])
          jsonEncode({
            'items': [
              {...row, ...patch},
            ],
          }),
        jsonEncode({
          'items': [row, row],
        }),
        jsonEncode({
          'items': [row],
        }).replaceFirst(
          '"canDecide":true',
          '"canDecide":false,"canDecide":true',
        ),
        jsonEncode({
          'items': [row],
        }),
      ];
      await t.show(
        TestApp(
          home: Approvals(
            account: 'reviewer',
            request: (route, body) async {
              calls.add(jsonDecode(body)['action']);
              return replies[calls.length - 1];
            },
          ),
        ),
      );
      await t.pump();
      for (var i = 1; i < replies.length; i++) {
        expect(
          see.text('Releases not available. Please reload.'),
          findsOneComponent,
        );
        expect(see.byType(ExpansionTile), findsNothing);
        await t.tap(see.text('Reload'));
        await t.pump();
      }
      await t.tap(see.text('Review · Open'));
      await t.pump();
      expect(see.text('Approve'), findsOneComponent);
      expect(calls, List.filled(replies.length, 'approvals'));
    },
  );
  for (final (can, saved) in [(false, false), (true, false), (true, true)]) {
    testDashboard('Review permission $can and receipt $saved', (t) async {
      await t.resize(430, 900);
      Map? sent;
      await t.show(
        TestApp(
          home: Approvals(
            request: (route, body) async {
              final data = jsonDecode(body);
              if (data['action'] == 'decide') {
                sent = data;
                return jsonEncode({'saved': saved});
              }
              return jsonEncode({
                "items": [review(can)],
              });
            },
          ),
        ),
      );
      await t.pump();
      await t.tap(see.text('Review · Open'));
      await t.pump();
      expect(see.text('Unit tests'), findsOneComponent);
      final approve = see.withText(OutlinedButton, 'Approve');
      if (!can) {
        expect(approve, findsNothing);
        return;
      }
      await t.enterText(see.byType(TextField).first, 'Target tested');
      await t.pump();
      expect(t.component<OutlinedButton>(approve).onPressed, isNull);
      await t.enterText(see.byType(TextField).last, 'Test report');
      await t.pump();
      expect(t.component<OutlinedButton>(approve).onPressed, isNotNull);
      // Flutter counts graphemes, both servers use Unicode scalar values.
      await t.enterText(see.byType(TextField).first, '🇩🇪' * 251);
      await t.pump();
      expect(t.component<OutlinedButton>(approve).onPressed, isNull);
      await t.enterText(see.byType(TextField).first, 'Target tested');
      await t.enterText(see.byType(TextField).last, '🇩🇪' * 501);
      await t.pump();
      expect(t.component<OutlinedButton>(approve).onPressed, isNull);
      await t.enterText(see.byType(TextField).last, 'Test report');
      await t.pump();
      final title = see.text('Review · Open');
      await t.pump();
      await t.tap(title);
      await t.pump();
      await t.tap(title);
      await t.pump();
      expect(see.text('Target tested'), findsOneComponent);
      expect(see.text('Test report'), findsOneComponent);
      await t.pump();
      await t.tap(approve);
      await t.pump();
      expect(
        see.text('Decision stored.'),
        saved ? findsOneComponent : findsNothing,
      );
      expect(
        see.text('Failed decision. Re-check status and eligibility.'),
        saved ? findsNothing : findsOneComponent,
      );
      expect(sent?['reason'], 'Target tested');
      expect(sent?['token'], 'a' * 64);
      expect(sent?['evidence'], 'Test report');
      expect(sent?['verdict'], 'approve');
    });
  }
}
