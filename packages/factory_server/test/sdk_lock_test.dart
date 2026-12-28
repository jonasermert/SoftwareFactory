import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('workspace members report the shared lock and independent projects keep their own', () async {
    final root = Directory(
      Directory.systemTemp
          .createTempSync('sdk-lock-')
          .resolveSymbolicLinksSync(),
    );
    addTearDown(() => root.delete(recursive: true));
    final package = Directory(p.join(root.path, 'packages', 'core'))
      ..createSync(recursive: true);
    final manifest = File(p.join(package.path, 'pubspec.yaml'))
      ..writeAsStringSync('name: core\nresolution: workspace\n');
    final denied = throwsA(isA<Denied>());
    expect(() => sdkLockfile(root, package), denied);
    File(p.join(root.path, 'pubspec.yaml'))
        .writeAsStringSync('name: suite\nworkspace: [packages/core]\n');
    final lock = File(p.join(root.path, 'pubspec.lock'))
      ..writeAsStringSync('packages: {}\n');
    expect(sdkLockfile(root, package).path, lock.path);
    expect(() => sdkLockfile(package, package), denied);
    manifest.writeAsStringSync('name: standalone\n');
    expect(
      sdkLockfile(root, package).path,
      p.join(package.path, 'pubspec.lock'),
    );
    if (!Platform.isWindows) {
      final linked = Link(p.join(root.path, 'alias'))..createSync(package.path);
      expect(() => sdkLockfile(root, Directory(linked.path)), denied);
      Link(p.join(package.path, 'pubspec.lock')).createSync(lock.path);
      expect(() => sdkLockfile(root, package), denied);
    }
  });
}
