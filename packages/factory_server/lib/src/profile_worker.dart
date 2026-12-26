import 'dart:io';

// Standalone entry point avoids compiling the dashboard inside a timed drill.
void main(List<String> args) {
  if (args.firstOrNull == '--profile-drill-worker') {
    final file = File('part');
    if (args.length != 2 ||
        !Directory.current.path
            .split(Platform.pathSeparator)
            .last
            .startsWith('factory-drill-')) {
      exitCode = 1;
      return;
    }
    if (args.last == 'write') {
      file.createSync(exclusive: true);
      file.writeAsStringSync('partial', flush: true);
      exitCode = 2;
    } else if (args.last != 'inspect' ||
        !file.existsSync() ||
        File('complete').existsSync() ||
        file.readAsStringSync() != 'partial') {
      exitCode = 1;
    }
    return;
  }
  exitCode = 1;
}
