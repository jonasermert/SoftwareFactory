import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

Future<void> main(List<String> args) async {
  if (args.isNotEmpty && !(args.length == 1 && args.first == '--check'))
    throw const FormatException('Expected --check or no arguments');
  final scratch = Directory.systemTemp.createTempSync('layer-editor-');
  try {
    final file = File('${scratch.path}/layers.js');
    final build = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'js',
      '-O2',
      '--no-source-maps',
      'tools/web/layers_web.dart',
      '-o',
      file.path,
    ]);
    if (build.exitCode != 0)
      throw StateError('${build.stdout}\n${build.stderr}');
    final js = file.readAsStringSync().replaceAll('\r\n', '\n');
    if (js.toLowerCase().contains('</script'))
      throw const FormatException('Unexpected closing script tag');
    final digest = base64Encode(sha256.convert(utf8.encode(js)).bytes);
    final template = File('tools/layers.template.html')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    final html = template
        .replaceFirst('@HASH@', digest)
        .replaceFirst('@SCRIPT@', js);
    final page = File('docs/tools/layers.html');
    if (args.isEmpty) {
      page.writeAsStringSync(html);
    } else if (page.readAsStringSync().replaceAll('\r\n', '\n') != html) {
      stderr.writeln(
        'Stale layer editor. Run dart run tools/web/build_layers.dart.',
      );
      exitCode = 1;
    }
  } finally {
    scratch.deleteSync(recursive: true);
  }
}
