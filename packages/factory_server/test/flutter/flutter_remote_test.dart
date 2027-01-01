@TestOn('!windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:factory_server/flutter_remote.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../../../infrastructure/flutter/runner.dart' as runner;

/// Starts its own process group like setsid, which macOS does not have.
const _group = ['/usr/bin/perl', '-e', r'setpgrp(0, 0); exec @ARGV or die'];

void main() {
  late Directory root, projects;
  late String socket;
  late ServerSocket server;
  late File script;

  setUp(() async {
    // Socket paths have a limit of about 100 characters.
    root = Directory(Directory('/tmp').resolveSymbolicLinksSync())
        .createTempSync('sf-');
    projects = Directory('${root.path}/projects/app')
      ..createSync(recursive: true);
    socket = '${root.path}/run.sock';
    script = File('${root.path}/flutter.sh');
    server = await ServerSocket.bind(
      InternetAddress(socket, type: InternetAddressType.unix),
      0,
    );
    server.listen(
      (client) => runner.serve(
        client,
        projects.parent,
        flutter: [..._group, '/bin/sh', script.path],
      ),
    );
  });
  tearDown(() async {
    await server.close();
    root.deleteSync(recursive: true);
  });

  Future<(int, String, String)> run(
    List<String> args, {
    String? folder,
    String? path,
  }) async {
    final out = <int>[], error = <int>[];
    final code = await remoteFlutter(
      args,
      socket: path ?? socket,
      folder: folder ?? projects.path,
      output: (data, {required isError}) =>
          (isError ? error : out).addAll(data),
    );
    return (code, utf8.decode(out), utf8.decode(error));
  }

  test('passes arguments, folder, output and exit code unchanged', () async {
    script.writeAsStringSync(r'''
pwd
for arg in "$@"; do printf '<%s>' "$arg"; done
echo Prüfung >&2
exit 7
''');
    final (code, out, error) = await run([
      '--suppress-analytics',
      'test',
      r'--name=^a "b" $x$',
    ]);
    expect(code, 7);
    expect(
      out,
      '${projects.path}\n<--suppress-analytics><test><--name=^a "b" \$x\$>',
    );
    expect(error, 'Prüfung\n');
  });

  test('delivers large output completely', () async {
    script.writeAsStringSync(
      'i=0; while [ \$i -lt 40000 ]; do echo "line \$i abcdefghijklmnop"; i=\$((i+1)); done',
    );
    final (code, out, _) = await run(['analyze']);
    expect(code, 0);
    final lines = const LineSplitter().convert(out);
    expect(lines, hasLength(40000));
    expect(lines.last, 'line 39999 abcdefghijklmnop');
  });

  test('other commands and folders never start', () async {
    script.writeAsStringSync('touch ${root.path}/started');
    for (final args in [
      ['build', 'web'],
      ['config'],
      <String>[],
    ]) {
      final (code, _, error) = await run(args);
      expect(code, 64);
      expect(error, contains('does not run'));
    }
    final outside = Directory('${root.path}/projects-other')..createSync();
    Link('${projects.path}/link').createSync(outside.path);
    for (final folder in [
      root.path,
      outside.path,
      '${projects.path}/link',
      '${projects.path}/../..',
    ])
      expect((await run(['test'], folder: folder)).$3, contains('only runs'));
    expect(
      (await run(['test'], folder: '${projects.path}/none')).$3,
      contains('cannot read'),
    );
    expect(File('${root.path}/started').existsSync(), false);
  });

  test('closing the connection stops the command and its children', () async {
    script.writeAsStringSync(
      '(sleep 2; touch ${root.path}/survived) & echo ready; wait',
    );
    final client = await Socket.connect(
      InternetAddress(socket, type: InternetAddressType.unix),
      0,
    );
    client.writeln(
      jsonEncode({
        'folder': projects.path,
        'args': ['test'],
      }),
    );
    await client.first;
    client.destroy();
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(File('${root.path}/survived').existsSync(), false);
  });

  test('a missing container is a failure with an explanation', () async {
    final (code, _, error) = await run(['test'], path: '${root.path}/none');
    expect(code, flutterUnavailable);
    expect(error, contains('does not answer'));
  });

  test('the overlay keeps project code away from the dashboard', () {
    final config = loadYaml(
      File('../../compose/compose.flutter.yaml').readAsStringSync(),
    );
    final flutter = config['services']['flutter'];
    expect(flutter['volumes'], [
      'flutter-socket:/flutter',
      'projects:/projects',
      'pub-cache:/pub-cache',
    ]);
    // The dashboard stays in the default network.
    expect(flutter['networks'], ['flutter']);
    expect(config['services']['dashboard'].containsKey('networks'), false);
    expect(flutter.containsKey('ports'), false);
    expect(flutter.containsKey('environment'), false);
    expect(flutter['read_only'], true);
    expect(flutter['cap_drop'], ['ALL']);
    expect(flutter['security_opt'], ['no-new-privileges:true']);
    final recipe = File('../../infrastructure/Dockerfile.dart')
        .readAsStringSync();
    final path = config['services']['dashboard']['environment']['PATH'];
    expect(recipe, contains('> ${path.split(':').first}/flutter'));
    expect(recipe, contains('/writable/flutter'));
  });
}
