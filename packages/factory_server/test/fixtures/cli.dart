import 'dart:io';

// Compiled as a separate executable in a temporary directory by terminal_test.
Future<void> main(List<String> args) async {
  if (Platform.environment.containsKey('FACTORY_SECRET')) exit(90);
  switch (args.first) {
    case '--version':
      print('cli 0.1.0');
    case 'config':
      stderr.writeln('checking');
      stderr.write('Authorization: Bearer synthetic-fragment');
      await stderr.flush();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      stderr.writeln('-suffix');
      await stderr.flush();
      exit(7);
    case 'assets':
      print('Inspecting fixture assets');
      stdout.writeln('password=fixture-secret');
      await stdout.flush();
      await Future<void>.delayed(const Duration(seconds: 60));
    case '--help':
      print('x' * 50000);
    case 'generate':
      if (args.contains('--dry-run')) return;
      if (args[2] == 'user_profile' &&
          File('pubspec.yaml')
              .readAsStringSync()
              .startsWith('name: factory_sample\n')) {
        final file = File('lib/models/user_profile.dart')
          ..createSync(recursive: true, exclusive: true);
        file.writeAsStringSync('class UserProfile {}\n');
        return;
      }
      Directory('lib').createSync();
      File('lib/example.dart').writeAsStringSync(
        args[2] == 'hidden' ? 'password=test' : 'class Example {}\n',
      );
      if (args[2] == 'invalid') File('other.dart').writeAsStringSync('invalid');
      if (args[2] == 'rollback')
        File('lib/other.dart').writeAsStringSync('class Other {}');
    default:
      print(Directory.current.uri.pathSegments.reversed.skip(1).first);
      print('password=ignored');
  }
}
