import 'dart:io';

/// Only used by live_reference_test in its temporary, private PATH.
List<String> offlineArgs(List<String> args) => switch (args) {
  ['--version'] => args,
  ['pub', 'get'] => [...args, '--offline'],
  ['analyze', '--fatal-infos'] ||
  ['test', '--coverage'] => [...args, '--no-pub'],
  _ => throw const FormatException('Unexpected Flutter invocation'),
};

Future<void> main(List<String> args) async {
  const flutter = String.fromEnvironment('FLUTTER_BINARY');
  if (flutter.isEmpty || !File(flutter).isAbsolute) {
    throw StateError('Expected absolute Flutter executable');
  }
  final process = await Process.start(
    flutter,
    offlineArgs(args),
    mode: ProcessStartMode.inheritStdio,
  );
  exitCode = await process.exitCode;
}
