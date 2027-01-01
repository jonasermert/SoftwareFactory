import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../dart_distribution.dart' show run;

/// Run a trusted, disposable test project through the compiled private bridge.
/// The test asserts that operator and provider secrets never reach Flutter.
Future<void> main(List<String> args) async {
  final full = args.length == 2 && args.last == '--full';
  if (!full && args.length != 1)
    throw const FormatException(
      'Pass the compiled server path and optionally --full',
    );
  final temp = Directory.systemTemp.createTempSync('flutter-engine-');
  final dir = Directory(p.join(temp.path, 'fixture'))..createSync();
  final root = dir.resolveSymbolicLinksSync();
  try {
    File(p.join(temp.path, 'checkouts.json'))
        .writeAsStringSync(jsonEncode({'demoexpenses': root}));
    File(p.join(root, 'pubspec.yaml')).writeAsStringSync('''
name: demoexpenses
environment:
  sdk: ^3.13.0
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  flutter_test:
    sdk: flutter
''');
    Directory(p.join(root, 'test')).createSync();
    File(p.join(root, 'test', 'probe_test.dart')).writeAsStringSync("""
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main(){
  test('private variables are filtered',(){
    for(final key in ['FACTORY_ROOT','GH_TEST','MY_TOKEN','GITHUB_ACTIONS','GIT_OPTIONAL_LOCKS']){
      expect(Platform.environment.containsKey(key),isFalse,reason:key);
    }
    expect(Platform.environment['CI'],'true');
  });
}
""");
    File(p.join(root, '.gitignore'))
        .writeAsStringSync('.dart_tool/\nbuild/\ncoverage/\n');
    if (full) {
      Directory(p.join(root, 'lib')).createSync();
      File(p.join(root, 'lib', 'add.dart'))
          .writeAsStringSync('int add(int a, int b) => a + b;\n');
      final fixture = File(p.join(root, 'test', 'probe_test.dart'));
      fixture.writeAsStringSync(
        "import 'package:demoexpenses/add.dart';\n" +
            fixture.readAsStringSync().replaceFirst(
              "    for(final key",
              "    expect(add(1,2), 3);\n    for(final key",
            ),
      );
    }
    await run(Platform.isWindows ? 'flutter.bat' : 'flutter', [
      'pub',
      'get',
      '--offline',
    ], cwd: root);
    for (final gitArgs in [
      ['init', '-b', 'main'],
      [
        'remote',
        'add',
        'origin',
        'https://github.com/sample_apps/demoexpenses.git',
      ],
      ['add', '.'],
      [
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.invalid',
        'commit',
        '-m',
        'fixture',
      ],
    ]) {
      await run('git', gitArgs, cwd: root);
    }
    final proc = await Process.start(
      File(args.first).absolute.path,
      ['desktop'],
      environment: {
        'FACTORY_ROOT': Directory.current.path,
        'FACTORY_LOCAL_SIGN_IN': '1',
        'FACTORY_STATE': temp.path,
        'GH_TEST': 'private',
        'MY_TOKEN': 'private',
      },
    );
    final messages = StreamIterator(
      proc.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    final errors = stderr.addStream(proc.stderr);
    Future<Map> call(String path, Map body) async {
      proc.stdin.writeln(jsonEncode({'path': path, 'body': jsonEncode(body)}));
      if (!await messages.moveNext().timeout(const Duration(minutes: 1)))
        throw StateError('Engine disconnected');
      final reply = jsonDecode(messages.current);
      if (reply['status'] != 200 || reply['body']['error'] != null)
        throw StateError('Request failed for $path');
      return reply['body'] as Map;
    }

    try {
      await call('setup', {
        'name': 'admin',
        'password': 'disposable profile test',
      });
      const key = 'demoexpenses';
      final request = {'key': key, 'directory': root, 'mode': 'test'};
      Future<Map> finish(String expected) async {
        for (var i = 0; i < 240; i++) {
          final status = await call('checks', {'action': 'status', 'key': key});
          if (status['active'] == null) {
            final row = (status['history'] as List).first;
            if (row['status'] != expected)
              throw StateError('Flutter check failed: ${status["output"]}');
            return status;
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        throw StateError('Flutter check timed out');
      }

      final first = await call('checks', {...request, 'action': 'start'});
      final initial = await finish('passed');
      if (initial['history'].single['id'] != first['launched'])
        throw StateError('Unexpected check ID');
      stdout.writeln(
        'Native Flutter subprocess and isolated environment passed.',
      );
      final file = File(p.join(root, 'test', 'probe_test.dart'));
      final original = file.readAsStringSync();
      final broken = original.replaceFirst(
        "expect(Platform.environment['CI'],'true');",
        "expect(Platform.environment['CI'],'incorrect');",
      );
      file.writeAsStringSync(broken);
      final failing = await call('checks', {...request, 'action': 'start'});
      final status = await finish('failed');
      final findings = status['diagnosis']['findings'] as List;
      Map? selected;
      final line =
          broken.split('\n').indexWhere((s) => s.contains("'incorrect'")) + 1;
      for (final (index, issue) in findings.indexed) {
        final point = (issue['locations'] as List).indexWhere(
          (p) => p['file'] == 'test/probe_test.dart' && p['line'] == line,
        );
        if (point >= 0)
          selected = {
            ...request,
            'selected': failing['launched'],
            'index': index,
            'point': point,
          };
      }
      if (selected == null) throw StateError('Missing finding: $findings');
      final preview = await call('checks', {
        ...selected,
        'action': 'repairPreview',
      });
      final proposal = preview['proposals'].single;
      if (file.readAsStringSync() != broken ||
          proposal['after'] != original.split('\n')[line - 1])
        throw StateError('Wrong repair proposal');
      final result = await call('checks', {
        ...selected,
        'action': 'repairApply',
        'token': proposal['token'],
      });
      if (result['started'] != true)
        throw StateError('Repair check not started');
      final passed = await finish('passed');
      if (passed['history'].first['trigger'] != 'repair' ||
          file.readAsStringSync() != original)
        throw StateError('Repair failed');
      await call('checks', {
        ...request,
        'action': 'repairUndo',
        'token': passed['undo']['id'],
      });
      if (file.readAsStringSync() != broken)
        throw StateError('Undo changed source');
      stdout.writeln(
        'Failure, preview, confirmed repair, rerun and undo passed.',
      );

      if (full) {
        Future<Map> start(String mode, {Map? series}) async {
          final launched = await call('checks', {
            ...request,
            'mode': mode,
            'action': 'start',
            if (series != null) 'bench': series,
          });
          final complete = await finish('passed');
          final row = complete['history'].first;
          if (row['id'] != launched['launched'] ||
              row['seconds'] <= 0 ||
              row['mode'] != mode) {
            throw StateError('Wrong check history for $mode');
          }
          return row;
        }

        // A sibling whose name shares the original prefix must not run.
        file.writeAsStringSync(
          original.replaceFirst(
            '\n}',
            "\n  test('private variables are filtered extra', () => fail('unexpected sibling'));\n}",
          ),
        );
        await call('checks', {...selected, 'action': 'rerun'});
        final exact = await finish('passed');
        if (exact['history'].first['rerunOf'] != failing['launched'] ||
            !exact['output'].contains('+1: All tests passed')) {
          throw StateError('Selective rerun was not isolated');
        }
        stdout.writeln('Only the diagnosed Flutter test ran.');
        file.writeAsStringSync(original);
        await start('analyze');
        final coverage = await start('coverage');
        if (coverage['coverage']?['covered'] == null ||
            coverage['coverage']['covered'] < 1 ||
            coverage['coverage']['percent'] != 100) {
          throw StateError('Missing fresh LCOV measurement');
        }
        stdout.writeln('Flutter analyze and measured coverage passed.');
        String? previous, seriesId;
        for (var attempt = 1; attempt <= 3; attempt++) {
          final row = await start(
            'test',
            series: {'count': 3, if (previous != null) 'previous': previous},
          );
          seriesId ??= row['series'];
          if (row['attempt'] != attempt ||
              row['series'] != seriesId ||
              row['commit'] != initial['history'].first['commit']) {
            throw StateError('Unrelated or out-of-sequence benchmark');
          }
          previous = row['id'];
        }
        stdout.writeln('All three Flutter benchmark attempts passed.');
        final marker = File(p.join(root, 'survived'));
        file.writeAsStringSync("""
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cancel process tree', () async {
    print('x' * 26000);
    print('READY_FOR_CANCEL');
    await Future<void>.delayed(const Duration(seconds: 5));
    File('survived').writeAsStringSync('bad');
  });
}
""");
        final started = await call('checks', {...request, 'action': 'start'});
        final clock = Stopwatch()..start();
        while (true) {
          final active = (await call('checks', {
            'key': key,
            'action': 'status',
          }))['active'];
          if (active == null ||
              active['id'] != started['launched'] ||
              clock.elapsed.inSeconds > 100) {
            throw StateError('Check exited before cancellation');
          }
          if (active['output'].contains('READY_FOR_CANCEL')) {
            await call('checks', {
              'key': key,
              'action': 'cancel',
              'id': active['id'],
            });
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
        final cancelled = await finish('cancelled');
        if (cancelled['history'].first['truncated'] != true ||
            cancelled['output'].length > 24000) {
          throw StateError('Console limit not applied');
        }
        await Future<void>.delayed(const Duration(milliseconds: 5300));
        if (marker.existsSync())
          throw StateError('Flutter descendant survived cancellation');
        stdout.writeln(
          'Cancellation, bounded logs and child termination passed.',
        );
      }
    } finally {
      await proc.stdin.close();
      await messages.cancel();
      await proc.exitCode.timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          proc.kill();
          return -1;
        },
      );
      await errors;
    }
  } finally {
    await temp.delete(recursive: true);
  }
}
