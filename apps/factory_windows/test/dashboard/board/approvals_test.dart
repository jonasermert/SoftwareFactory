import 'dart:convert';

import 'package:factory_core/orders.dart';
import 'package:factory_windows/dashboard/board/approvals.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets(
    'a changed order or inconsistent permission cannot become actionable',
    (t) async {
      await t.binding.setSurfaceSize(const Size(430, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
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
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Approvals(
              account: 'reviewer',
              request: (route, body) async {
                calls.add(jsonDecode(body)['action']);
                return replies[calls.length - 1];
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (var i = 1; i < replies.length; i++) {
        expect(
          find.text('Releases not available. Please reload.'),
          findsOneWidget,
        );
        expect(find.byType(ExpansionTile), findsNothing);
        await t.tap(find.text('Reload'));
        await t.pumpAndSettle();
      }
      await t.tap(find.text('Review · Open'));
      await t.pumpAndSettle();
      expect(find.text('Approve'), findsOneWidget);
      expect(calls, List.filled(replies.length, 'approvals'));
    },
  );
  for (final (can, saved) in [(false, false), (true, false), (true, true)]) {
    testWidgets('Review permission $can and receipt $saved', (t) async {
      await t.binding.setSurfaceSize(const Size(430, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      Map? sent;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Approvals(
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
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Review · Open'));
      await t.pumpAndSettle();
      expect(find.text('Unit tests'), findsOneWidget);
      final approve = find.widgetWithText(OutlinedButton, 'Approve');
      if (!can) {
        expect(approve, findsNothing);
        return;
      }
      await t.enterText(find.byType(TextField).first, 'Target tested');
      await t.pumpAndSettle();
      expect(t.widget<OutlinedButton>(approve).onPressed, isNull);
      await t.enterText(find.byType(TextField).last, 'Test report');
      await t.pumpAndSettle();
      expect(t.widget<OutlinedButton>(approve).onPressed, isNotNull);
      // Flutter counts graphemes, both servers use Unicode scalar values.
      await t.enterText(find.byType(TextField).first, '🇩🇪' * 251);
      await t.pumpAndSettle();
      expect(t.widget<OutlinedButton>(approve).onPressed, isNull);
      await t.enterText(find.byType(TextField).first, 'Target tested');
      await t.enterText(find.byType(TextField).last, '🇩🇪' * 501);
      await t.pumpAndSettle();
      expect(t.widget<OutlinedButton>(approve).onPressed, isNull);
      await t.enterText(find.byType(TextField).last, 'Test report');
      await t.pumpAndSettle();
      final title = find.text('Review · Open');
      await t.ensureVisible(title);
      await t.pumpAndSettle();
      await t.tap(title);
      await t.pumpAndSettle();
      await t.tap(title);
      await t.pumpAndSettle();
      expect(find.text('Target tested'), findsOneWidget);
      expect(find.text('Test report'), findsOneWidget);
      await t.ensureVisible(approve);
      await t.pumpAndSettle();
      await t.tap(approve);
      await t.pumpAndSettle();
      expect(
        find.text('Decision stored.'),
        saved ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Failed decision. Re-check status and eligibility.'),
        saved ? findsNothing : findsOneWidget,
      );
      expect(sent?['reason'], 'Target tested');
      expect(sent?['token'], 'a' * 64);
      expect(sent?['evidence'], 'Test report');
      expect(sent?['verdict'], 'approve');
    });
  }
}
