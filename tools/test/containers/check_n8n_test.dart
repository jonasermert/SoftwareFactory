import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../../checks/check_n8n.dart';

String execution({
  String status = 'ok',
  String outcome = 'success',
  bool error = false,
}) => jsonEncode({
  'status': 'success',
  'finished': true,
  'data': {
    'resultData': {
      'lastNodeExecuted': 'Factory health',
      if (error) 'error': {'message': 'operation failed'},
      'runData': {
        'Factory health': [
          {
            'executionStatus': outcome,
            'data': {
              'main': [
                [
                  {
                    'json': {'status': status},
                  },
                ],
              ],
            },
          },
        ],
      },
    },
  },
});

void main() {
  test('only accepts an unambiguous successful HTTP node', () {
    expect(healthyExecution(execution()), isTrue);
    expect(healthyExecution('Broker ready\n${execution()}'), isTrue);
    for (final value in [
      '',
      '{"status":"ok"}',
      '${execution()}\n${execution()}',
      execution(error: true),
      execution(status: 'failed'),
      execution(outcome: 'error'),
    ]) {
      expect(healthyExecution(value), isFalse);
    }
  });

  test('disposable Compose project imports eight inactive workflows and uses a fresh CLI container', () async {
    final calls = <String>[];
    final keys = <String>{};
    final projects = <String>{};
    late Directory temp;
    await checkSidecar(
      'n8nio/n8n:local',
      compose: (dir, env, args) async {
        temp = dir;
        expect(args.first, '-p');
        projects.add(args[1]);
        expect(args[1], matches(RegExp(r'^sf-n8n-[a-f0-9]{24}$')));
        expect(env.keys.where((k) => k.startsWith('FACTORY_N8N')), isEmpty);
        keys.add(env['N8N_ENCRYPTION_KEY']!);
        final files = Directory('${dir.path}/infrastructure/n8n/workflows')
            .listSync()
            .cast<File>();
        expect(files, hasLength(8));
        for (final f in files) {
          expect(jsonDecode(f.readAsStringSync())['active'], false);
        }
        final health = jsonDecode(
          files
              .singleWhere((f) => f.path.endsWith('factory-health.json'))
              .readAsStringSync(),
        );
        final cmd = args[args.indexOf('automation') + 1];
        calls.add(cmd);
        if (cmd == 'run') {
          expect(
            args,
            containsAllInOrder([
              '--rm',
              '--no-deps',
              '--pull',
              'never',
              '-T',
              'n8n',
            ]),
          );
          if (args.contains('execute')) {
            expect(args, contains('--id=${health['id']}'));
            return execution();
          }
          expect(args, contains('import:workflow'));
          return 'Successfully imported 8 workflows.';
        }
        return '';
      },
    );
    expect(calls, ['config', 'up', 'run', 'run', 'down']);
    expect(keys.single, hasLength(64));
    expect(projects, hasLength(1));
    expect(temp.existsSync(), isFalse);
  });

  test('startup, import and execution failure clean up this project and its volume', () async {
    for (final phase in ['up', 'import:workflow', 'execute']) {
      late Directory root;
      final calls = <List<String>>[];
      await expectLater(
        checkSidecar(
          'local',
          compose: (dir, env, args) async {
            root = dir;
            calls.add(args);
            if (args.contains(phase)) throw StateError('failed');
            if (args.contains('import:workflow'))
              return 'Successfully imported 8 workflows.';
            return '';
          },
        ),
        throwsStateError,
      );
      expect(
        calls.last,
        containsAllInOrder([
          calls.first[1],
          'down',
          '--volumes',
          '--remove-orphans',
        ]),
      );
      expect(calls.any((call) => call.contains(phase)), isTrue);
      expect(root.existsSync(), isFalse);
    }
  });
}
