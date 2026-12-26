import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:factory_core/factory_core.dart'
    show checkoutEnvironment, decodeUniqueJson;
import 'package:path/path.dart' as p;

import 'dart_distribution.dart' show copyTree;
import 'web_smoke.dart';

({String revision, String version}) verifyPortableBuild(
  Directory bundle,
  String launcherRevision,
  Map metadata,
) {
  final marker = File(p.join(bundle.path, 'factory-commit.txt'));
  final recorded = marker.existsSync()
      ? marker.readAsStringSync().trim()
      : null;
  final revision = recorded ?? '';
  final version = File(p.join(bundle.path, 'VERSION'))
      .readAsStringSync()
      .trim();
  if ((recorded != null &&
          (!RegExp(r'^[0-9a-f]{40}$').hasMatch(recorded) ||
              recorded != launcherRevision)) ||
      metadata['commit'] != revision ||
      metadata['version'] != version) {
    throw StateError('Portable web build does not match the packaged engine');
  }
  return (revision: revision, version: version);
}

Future<void> main() async {
  final receipt = File('.factory/portable-dart-revision').readAsLinesSync();
  if (receipt.length != 2) throw StateError('Invalid native package receipt');
  final name = receipt[1];
  if (!RegExp(r'^SoftwareFactory-Dart-[A-Za-z0-9_-]+$').hasMatch(name))
    throw StateError('Bad package name');
  final base = await Directory.systemTemp.createTemp('portable trial ');
  final profile = p.join(base.path, 'state');
  final bundle = p.join(base.path, 'distribution');
  final exe = p.join(bundle, 'bin', 'factory_server');
  final env = checkoutEnvironment(Platform.environment)
    ..remove('FLUTTER_ROOT')
    ..remove('PUB_CACHE')
    ..['PATH'] = base.path;
  final random = Random.secure();
  final password = base64Url.encode(
    List.generate(32, (_) => random.nextInt(256)),
  );
  final source = '.factory/$name';
  try {
    final initialManifest = await File(
      p.join(source, 'apps/factory_dashboard/build/dart-web/version.json'),
    ).readAsString();
    final metadata = decodeUniqueJson(initialManifest) as Map;
    copyTree(source, bundle);
    final (:revision, :version) = verifyPortableBuild(
      Directory(bundle),
      receipt.first,
      metadata,
    );
    final files = Directory(bundle)
        .listSync(recursive: true, followLinks: false);
    if (files.any(
          (file) => [
            '.py',
            '.pyc',
            '.sqlite3',
            '.map',
          ].contains(p.extension(file.path)),
        ) ||
        files.where((file) => p.basename(file.path) == 'worker.md').length !=
            16) {
      throw StateError('Invalid native package contents');
    }
    final setup = await Process.start(
      exe,
      ['desktop'],
      workingDirectory: base.path,
      environment: {
        ...env,
        'FACTORY_ROOT': bundle,
        'FACTORY_LOCAL_SIGN_IN': '1',
        'FACTORY_STATE': profile,
      },
      includeParentEnvironment: false,
    );
    final errors = setup.stderr.drain<void>();
    final output = setup.stdout.transform(utf8.decoder).join();
    setup.stdin.writeln(
      jsonEncode({
        'path': 'setup',
        'body': jsonEncode({'name': 'admin', 'password': password}),
      }),
    );
    await setup.stdin.close();
    final setupCode = await setup.exitCode.timeout(
      const Duration(seconds: 45),
      onTimeout: () async {
        setup.kill(ProcessSignal.sigkill);
        await setup.exitCode;
        throw TimeoutException('Profile setup timed out');
      },
    );
    if (setupCode != 0 || jsonDecode(await output)['status'] != 200)
      throw StateError('Profile setup failed');
    await errors;
    String? expectedBoard;
    for (var i = 0; i < 2; i++) {
      final child = await Process.start(
        exe,
        [
          'portable',
          '--offline',
          '--no-browser',
          '--state',
          profile,
          '--ephemeral',
        ],
        workingDirectory: base.path,
        environment: {
          ...env,
          'FACTORY_ROOT': base.path,
          'FACTORY_LOCAL_SIGN_IN': '1',
          'FACTORY_STATE': p.join(base.path, 'wrong'),
        },
        includeParentEnvironment: false,
      );
      final drain = child.stderr.drain<void>();
      final ready = Completer<int?>();
      final marker = RegExp(
        r'^Software Factory · http://127\.0\.0\.1:([1-9][0-9]{0,4})/ · Quit with Ctrl\+C$',
      );
      final outputDone = child.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach((line) {
            final match = marker.firstMatch(line);
            if (match != null && !ready.isCompleted)
              ready.complete(int.parse(match[1]!));
          })
          .whenComplete(() {
            if (!ready.isCompleted) ready.complete(null);
          });
      WebProbe? web;
      try {
        await child.stdin.close();
        final port = await ready.future.timeout(const Duration(seconds: 30));
        if (port == null) throw StateError('Portable dashboard did not bind');
        web = WebProbe(port);
        await web.ready(revision, version, expectedManifest: initialManifest);
        await web.smoke(flutter: true, expectedManifest: initialManifest);
        await web.login(password);
        expectedBoard = await web.board(
          'Portable restart fixture',
          create: i == 0,
          previous: expectedBoard,
        );
        if (Directory(p.join(base.path, 'wrong')).existsSync())
          throw StateError('Wrong state selected');
      } finally {
        web?.close();
        child.kill();
        // The server can still be writing its local connection hint. Keep
        // both pipes open through process exit, including on a fast runner.
        final code = await child.exitCode.timeout(
          const Duration(seconds: 45),
          onTimeout: () {
            child.kill(ProcessSignal.sigkill);
            throw TimeoutException('Portable shutdown timed out');
          },
        );
        await Future.wait([outputDone, drain]);
        if (code != 0)
          throw StateError('Unclean shutdown on run ${i + 1}, exit $code');
      }
    }
    stdout.writeln('Portable app assets and board passed two starts.');
  } finally {
    await base.delete(recursive: true);
  }
}
