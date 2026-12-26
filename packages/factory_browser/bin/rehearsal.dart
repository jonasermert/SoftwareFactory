import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:factory_browser/fresh_profile.dart';
import 'package:factory_server/factory_server.dart';

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption('commit', mandatory: true)
    ..addOption('out', mandatory: true)
    ..addOption('sdk')
    ..addOption('sha256')
    ..addFlag('online', negatable: false);
  try {
    final options = parser.parse(args);
    final commit = options.option('commit')!;
    final root = Directory.current;
    final file = File(options.option('out')!);
    String digest;
    if (options.rest.length != 1) throw const FormatException();
    switch (options.rest.single) {
      case 'run':
        final sdk = options.option('sdk');
        if (sdk == null || options.wasParsed('sha256'))
          throw const FormatException();
        digest = await runRehearsal(
          root,
          Directory(sdk),
          commit,
          file,
          online: options.flag('online'),
          browserProbe: () => freshProfile(
            root,
            Directory('apps/factory_dashboard/build/dart-web'),
            executable: Platform.environment['FACTORY_CHROMIUM'],
          ),
        );
      case 'verify':
        if (options.wasParsed('sdk') ||
            options.flag('online') ||
            !options.wasParsed('sha256'))
          throw const FormatException();
        digest = options.option('sha256')!;
      default:
        throw const FormatException();
    }
    final result = verifyRehearsal(root, file, digest, commit);
    stdout.writeln(
      jsonEncode({
        'commit': commit,
        'sha256': digest,
        'desktop': result['desktop'],
        'browser': result['browser'],
        'flutter': result['sdk']['flutter'],
        'release': null,
      }),
    );
  } on Denied catch (e) {
    stderr.writeln('Rehearsal stopped. ${e.reason}');
    exitCode = 2;
  } catch (e) {
    stderr.writeln(
      'Rehearsal failed (${e.runtimeType}). Run with --sdk DIRECTORY or verify with --sha256 HASH.\n${parser.usage}',
    );
    exitCode = 2;
  }
}
