import '../support.dart';

import 'dart:convert';

import 'package:factory_core/orders.dart';
import 'package:factory_dashboard/board/work_order.dart';

void main() {
  testDashboard(
    'Only a checked revision can be exported and a linked issue stays fixed',
    (t) async {
      await t.resize(430, 900);
      final calls = <Map>[];
      String? saved;
      final doc = {
        'version': 1,
        'schema': orderSchema,
        'taskId': 2,
        'taskRevision': 3,
        'title': 'Test card',
        'project': 'demo',
        'repository': 'sample_apps/demo',
        'commit': 'b' * 40,
        'issue': '82',
        'goal': 'Target',
        'scope': 'Board',
        'criteria': '',
        'tests': 'Component',
        'limits': 'Local',
      };
      await t.show(
        TestApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) => WorkOrder(
                  task: const {'id': 2, 'project': 'demo', 'revision': 3},
                  editable: true,
                  save: (name, value) {
                    expect(name, 'order-2-v1');
                    saved = value;
                  },
                  request: (route, body) async {
                    expect(route, 'overview');
                    final args = jsonDecode(body);
                    calls.add(args);
                    final preview = {...doc, ...?args['fields'] as Map?};
                    return jsonEncode({
                      'document': {...preview, 'sha256': orderHash(preview)},
                      'errors': args['fields'] == null
                          ? ['Lack of acceptance criteria']
                          : [],
                      'linked': true,
                      'changes': [],
                    });
                  },
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await t.tap(see.text('Open'));
      await t.pump();
      final export = see.withText(FilledButton, 'Export JSON');
      expect(t.component<FilledButton>(export).onPressed, isNull);
      final source = see.byKey(const ValueKey('order-0-issue'));
      expect(t.component<TextField>(source).readOnly, isTrue);
      final criteria = see.byKey(const ValueKey('order-0-criteria'));
      await t.enterText(criteria, 'Testable');
      await t.pump();
      await t.tap(see.text('Preview check'));
      await t.pump();
      await t.tap(export);
      await t.pump();
      expect(jsonDecode(saved!)['criteria'], 'Testable');
      expect(calls.last['preview'], verifyOrder(jsonDecode(saved!))['sha256']);
      expect(calls.last['action'], 'orderExport');
    },
  );
  for (final mismatch in [
    'none',
    'plan version',
    'document task',
    'plan commit',
    'latest digest',
    'requested tests',
    'worker',
    'check',
    'profile digest',
    'missing SDK',
    'conflicts',
    'change',
  ]) {
    testDashboard('Viewer reads historical revision with mismatch $mismatch', (
      t,
    ) async {
      final doc = {
        'schema': orderSchema,
        'project': 'demo',
        'repository': 'sample_apps/demo',
        'taskId': mismatch == 'document task' ? 3 : 2,
        'taskRevision': 1,
        'commit': 'b' * 40,
        'version': 2,
        'title': 'Task',
        'issue': '82',
        'goal': 'New',
        'scope': 'Board',
        'criteria': 'OK',
        'tests': 'UI',
        'limits': 'Local',
      };
      await t.show(
        TestApp(
          home: WorkOrder(
            task: {
              'id': 2,
              'project': 'demo',
              'revision': 3,
              'order': {
                'version': 2,
                'sha256': mismatch == 'latest digest'
                    ? 'd' * 64
                    : orderHash(doc),
              },
            },
            editable: false,
            request: (route, body) async {
              expect(jsonDecode(body)['action'], 'orderRead');
              return jsonEncode({
                'document': {...doc, 'sha256': orderHash(doc)},
                'plan': {
                  'schema': 'softwarefactory.order-plan.v1',
                  'approved': false,
                  'order': {
                    'version': mismatch == 'plan version' ? 1 : 2,
                    'sha256': orderHash(doc),
                    'taskId': 2,
                    'taskRevision': 1,
                    'commit': mismatch == 'plan commit'
                        ? 'c' * 40
                        : doc['commit'],
                  },
                  'profile': {
                    'key': 'demo',
                    'type': 'flutter-app',
                    'sha256': mismatch == 'profile digest'
                        ? 'invalid'
                        : 'b' * 64,
                  },
                  'workers': [
                    if (mismatch == 'worker') null,
                    {'name': 'flutter-builder', 'reason': 'Flutter'},
                  ],
                  'checks': [
                    if (mismatch == 'check') {'name': 'incomplete'},
                    {'name': 'flutter test', 'reason': 'Regressions'},
                  ],
                  'requiredSdks': ['flutter'],
                  'conflicts': ['Test waiver', if (mismatch == 'conflicts') 42],
                  'requestedTests': mismatch == 'requested tests'
                      ? 'Unrelated'
                      : 'UI',
                },
                'missingSdks': [
                  mismatch == 'missing SDK' ? 'unknown' : 'flutter',
                ],
                'changes': [
                  if (mismatch == 'change') {'label': 'Target'},
                  {'label': 'Target', 'before': 'Old', 'after': 'New'},
                ],
              });
            },
          ),
        ),
      );
      await t.pump();
      if (mismatch != 'none') {
        expect(see.textContaining('Order not available.'), findsOneComponent);
        expect(see.textContaining('Test run ·'), findsNothing);
        expect(see.text('Export JSON'), findsNothing);
        return;
      }
      expect(see.text('Changes compared to v1'), findsOneComponent);
      expect(see.text('Export JSON'), findsNothing);
      await t.tap(see.text('Test run · v2 · 1 Worker'));
      await t.pump();
      expect(see.text('flutter-builder'), findsOneComponent);
      expect(see.text('flutter test'), findsOneComponent);
      expect(see.text('Missing on the host · flutter'), findsOneComponent);
      expect(see.text('Conflict · Test waiver'), findsOneComponent);
    });
  }
  for (final mismatch in ['digest', 'version', 'text', 'errors', 'duplicate']) {
    testDashboard('reject a changed export response ($mismatch)', (t) async {
      final original = {
        'schema': orderSchema,
        'taskId': 2,
        'taskRevision': 3,
        'version': 1,
        'project': 'demo',
        'repository': 'sample_apps/demo',
        'commit': 'b' * 40,
        'issue': '82',
        'title': 'Änderung 👋',
        'goal': 'New',
        'scope': 'Board',
        'criteria': 'OK',
        'limits': 'Local',
        'tests': 'Unit',
      };
      final downloads = <String>[];
      var attempts = 0;
      await t.show(
        TestApp(
          home: WorkOrder(
            task: const {'id': 2, 'project': 'demo', 'revision': 3},
            editable: true,
            save: (_, value) => downloads.add(value),
            request: (_, body) async {
              final export = jsonDecode(body)['action'] == 'orderExport';
              if (export) attempts++;
              final doc = {
                ...original,
                if (export && mismatch == 'version') 'version': 2,
                if (export && mismatch == 'text') 'tests': 'Replaced',
              };
              final result = jsonEncode({
                'document': {
                  ...doc,
                  'sha256': export && mismatch == 'digest'
                      ? 'f' * 64
                      : orderHash(doc),
                },
                'changes': [],
                'errors': [if (export && mismatch == 'errors') 'Blocked'],
                'linked': false,
              });
              return export && mismatch == 'duplicate'
                  ? result.replaceFirst(
                      '"version":1',
                      '"version":2,"version":1',
                    )
                  : result;
            },
          ),
        ),
      );
      await t.pump();
      final export = see.withText(FilledButton, 'Export JSON');
      await t.tap(export);
      await t.pump();
      expect(attempts, 1);
      expect(downloads, isEmpty);
      expect(see.textContaining('Order not available.'), findsOneComponent);
      expect(t.component<FilledButton>(export).onPressed, isNull);
      await t.tap(see.text('Preview check'));
      await t.pump();
      expect(t.component<FilledButton>(export).onPressed, isNotNull);
      expect(attempts, 1);
    });
  }
}
