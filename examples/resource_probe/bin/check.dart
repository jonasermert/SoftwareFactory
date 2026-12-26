import 'dart:async';
import 'dart:convert';
import 'package:factory_resource_probe/resource_probe.dart';

Future<void> main() async {
  final scope = ResourceProbe('search');
  final events = StreamController<int>();
  final stop = scope.listen<int>(events.stream, (_) {});
  await stop();
  await stop();
  await events.close();
  final periodic = scope.repeat(const Duration(minutes: 1), (_) {});
  final pending = StreamController<int>();
  scope.listen<int>(pending.stream, (_) {});
  final before = await scope.finish();
  if (before[1] != 1 || before[2] != 1 || periodic.isActive || pending.hasListener) {
    throw StateError('Unexpected resource lifetime');
  }
  await pending.close();
  print(jsonEncode({'open': [before]}));
}
