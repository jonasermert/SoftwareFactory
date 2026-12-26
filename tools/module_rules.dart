import 'dart:convert';
import 'dart:io';

import 'package:factory_core/layers.dart';

void main(List<String> args) {
  try {
    final check = args.contains('--check');
    final paths = args.where((arg) => arg != '--check').toList();
    if (paths.length != 1 || paths.single.startsWith('-'))
      throw const FormatException('Expected rules.json [--check]');
    final data = jsonDecode(File(paths.single).readAsStringSync());
    if (data is! LayerData) throw const FormatException('JSON object required');
    final report = reviewLayers(data);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
    if (check && report['new'].isNotEmpty) exitCode = 1;
  } catch (error) {
    stderr.writeln(
      error is FormatException
          ? error.message
          : 'Invalid layer rules or missing file',
    );
    exitCode = 2;
  }
}
