import 'dart:io';

import 'package:factory_server/factory_server.dart';

Future<void> main(List<String> args) async {
  final state = Directory(args[0]);
  final app = await Dashboard.open(
    Directory('../..'),
    state,
    desktopMode: true,
  );
  final checks = FlutterChecks(
    app,
    execute: (dir, args, stop, log) async {
      File('${state.path}/launches').writeAsStringSync(
        '${args.first}\n',
        mode: FileMode.append,
        flush: true,
      );
      return 0;
    },
  );
  final monitor = FlutterMonitor(app, checks);
  try {
    File('${state.path}/ready-$pid').createSync();
    for (var i = 0; i < 500; i++) {
      if (state.listSync().where((f) => f.path.contains('ready-')).length == 2)
        break;
      if (i == 499) throw StateError('Second participant missing');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await monitor.tick(int.parse(args[1]));
    if (monitor.issue != null) throw StateError(monitor.issue!);
  } finally {
    await monitor.close();
    await app.close();
  }
}
