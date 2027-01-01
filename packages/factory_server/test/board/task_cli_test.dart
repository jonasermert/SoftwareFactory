import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

Object? normalize(Object? value) {
  if (value is List) return value.map(normalize).toList();
  if (value is Map)
    return {
      for (final entry in value.entries)
        if (entry.key != 'created') entry.key: normalize(entry.value),
    };
  return value;
}

void main() {
  test('replay Python board CLI sequence with exact exit codes and milestone proofs', () async {
    final folder = Directory.systemTemp.createTempSync('operator-');
    addTearDown(() => folder.delete(recursive: true));
    final app = await Dashboard.open(Directory('../..'), folder);
    addTearDown(app.db.close);
    final commands = TaskCommands(app.board);
    final cases = jsonDecode(
      File('../../docs/contracts/tasks.json').readAsStringSync(),
    ) as List;
    expect(cases, hasLength(25));
    for (final item in cases) {
      Object? data;
      final errors = <String>[];
      final args = (item['args'] as List).cast<String>();
      final status = await commands.run(
        args,
        (result) => data = result,
        errors.add,
      );
      expect(status, item['status'], reason: '$args $errors');
      expect(normalize(data), item['result'], reason: '$args $errors');
    }
  });
}
