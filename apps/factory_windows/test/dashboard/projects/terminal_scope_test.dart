import 'dart:async';
import 'dart:convert';

import 'package:factory_windows/dashboard/projects/project_terminal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final finished in [true, false]) {
    testWidgets(
      'a click during polling only cancels the same running job (finished=$finished)',
      (tester) async {
        final poll = Completer<void>();
        final calls = <String>[];
        Future<String> request(String path, String raw) async {
          final body = jsonDecode(raw);
          final op = body['op'] as String;
          calls.add(op);
          if (op == 'list') {
            return jsonEncode({
              'projects': ['demo'],
              'configured': true,
              'readiness': {
                'ready': true,
                'verified': false,
                'reason': 'Local',
              },
              'jobs': [],
              'commands': ['cli info'],
            });
          }
          if (op == 'poll') await poll.future;
          if (op == 'cancel') expect(body['id'], 'sample');
          return jsonEncode({
            'id': 'sample',
            'project': 'demo',
            'command': 'cli info',
            'output': 'Local output',
            'elapsed': 1,
            'state': op == 'cancel'
                ? 'cancelled'
                : op == 'poll' && finished
                ? 'passed'
                : 'running',
          });
        }

        await tester.pumpWidget(
          MaterialApp(
            home: ProjectTerminal(initial: 'demo', request: request),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 650));
        expect(calls, ['list', 'start', 'poll']);
        final button = find.byType(FilledButton);
        expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
        await tester.tap(find.text('Cancel'));
        await tester.pump();
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        expect(calls, ['list', 'start', 'poll']);
        poll.complete();
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 2));
        expect(calls, ['list', 'start', 'poll', if (!finished) 'cancel']);
        expect(
          find.textContaining(finished ? 'Successful' : 'Cancelled'),
          findsOneWidget,
        );
      },
    );
  }

  for (final reject in [false, true]) {
    testWidgets(
      'terminal polls, cancels and clears the previous checkout on change (denied=$reject)',
      (tester) async {
        final calls = <String>[];
        Future<String> request(String path, String raw) async {
          final body = jsonDecode(raw);
          expect(path, 'overview');
          expect(body['action'], 'cli');
          final name = body['project'];
          final op = body['op'];
          calls.add('$name/$op');
          if (op == 'list') {
            if (name == 'other' && reject)
              return jsonEncode({'error': 'denied'});
            return jsonEncode({
              'projects': ['demo', 'other'],
              'configured': true,
              'jobs': [],
              'readiness': {
                'ready': name == 'demo',
                'verified': name == 'demo',
                'commit': 'a' * 40,
                'write': false,
                'checks': false,
                'reason': 'Checking origin',
              },
              'commands': ['cli info'],
            });
          }
          expect(name, 'demo');
          if (op == 'start') {
            expect(body['command'], 'cli info');
          } else {
            expect(body['id'], 'sample');
          }
          return jsonEncode({
            'project': name,
            'id': 'sample',
            'command': 'cli info',
            'state': op == 'cancel' ? 'cancelled' : 'running',
            'output': op == 'start' ? 'Example output' : 'Updated output',
            'elapsed': 1,
            'code': null,
            'truncated': false,
            'confirm': false,
          });
        }

        await tester.pumpWidget(
          MaterialApp(
            home: ProjectTerminal(initial: 'demo', request: request),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Start-up ready'), findsOneWidget);
        await tester.tap(find.byTooltip('Orders'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('cli info').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextField));
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(find.text('Example output'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pump();
        expect(find.text('Updated output'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Cancelled'), findsOneWidget);
        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('other').last);
        await tester.pumpAndSettle();
        expect(
          find.text(reject ? 'denied' : 'Checking origin'),
          findsOneWidget,
        );
        expect(find.text('Updated output'), findsNothing);
        expect(find.text('Start-up ready'), findsNothing);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        await tester.pump(const Duration(seconds: 2));
        expect(calls, [
          'demo/list',
          'demo/start',
          'demo/poll',
          'demo/cancel',
          'other/list',
        ]);
      },
    );
  }
}
