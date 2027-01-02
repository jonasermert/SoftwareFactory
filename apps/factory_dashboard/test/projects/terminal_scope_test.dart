import '../support.dart';

import 'dart:async';
import 'dart:convert';

import 'package:factory_dashboard/projects/project_terminal.dart';

void main() {
  for (final finished in [true, false]) {
    testDashboard(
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

        await tester.show(
          TestApp(
            home: ProjectTerminal(initial: 'demo', request: request),
          ),
        );
        await tester.pump();
        await tester.tap(see.text('Start'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
        expect(calls, ['list', 'start', 'poll']);
        final button = see.byType(FilledButton);
        expect(tester.component<FilledButton>(button).onPressed, isNotNull);
        await tester.tap(see.text('Cancel'));
        await tester.pump();
        expect(tester.component<FilledButton>(button).onPressed, isNull);
        expect(calls, ['list', 'start', 'poll']);
        poll.complete();
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(calls, ['list', 'start', 'poll', if (!finished) 'cancel']);
        expect(
          see.textContaining(finished ? 'Successful' : 'Cancelled'),
          findsOneComponent,
        );
      },
    );
  }

  for (final reject in [false, true]) {
    testDashboard(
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

        await tester.show(
          TestApp(
            home: ProjectTerminal(initial: 'demo', request: request),
          ),
        );
        await tester.pump();
        expect(see.text('Start-up ready'), findsOneComponent);
        await tester.tap(see.byTooltip('Orders'));
        await tester.pump();
        await tester.tap(see.text('cli info').last);
        await tester.pump();
        await tester.submit(see.byType(TextField));
        await tester.pump();
        expect(see.text('Example output'), findsOneComponent);
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pump();
        expect(see.text('Updated output'), findsOneComponent);
        await tester.tap(see.text('Cancel'));
        await tester.pump();
        expect(see.textContaining('Cancelled'), findsOneComponent);
        await tester.choose(see.text('demo'), 'other');
        expect(
          see.text(reject ? 'denied' : 'Checking origin'),
          findsOneComponent,
        );
        expect(see.text('Updated output'), findsNothing);
        expect(see.text('Start-up ready'), findsNothing);
        expect(
          tester.component<FilledButton>(see.byType(FilledButton)).onPressed,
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
