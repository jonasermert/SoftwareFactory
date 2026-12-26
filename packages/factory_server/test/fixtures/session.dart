import 'dart:io';

// Leave an uncooperative child in the same process group, with inherited
// output pipes. The runner must stop it when the parent exits successfully.
Future<void> main(List<String> args) async {
  final started = File('started');
  if (args.isEmpty) {
    await Process.start(Platform.resolvedExecutable, [
      Platform.script.toFilePath(),
      'child',
    ], mode: ProcessStartMode.inheritStdio);
    while (!started.existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    stdout.add([0, 255, 10]);
    stderr.write('diagnostic\n');
    await stdout.flush();
    await stderr.flush();
    exit(0);
  }
  ProcessSignal.sigterm.watch().listen((_) {});
  started.createSync();
  await Future<void>.delayed(const Duration(seconds: 2));
  File('leaked').createSync();
  exit(1);
}
