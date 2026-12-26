import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  const profile = <String, Object?>{
    'type': 'flutter-app',
    'name': 'demo',
    'directory': 'app',
    'required': ['lib/main.dart'],
  };
  setUp(() async {
    root = await Directory.systemTemp.createTemp('factory-checkout-');
    final app = Directory('${root.path}/app');
    await Directory('${app.path}/lib/features').create(recursive: true);
    await Directory('${app.path}/test/nested').create(recursive: true);
    await File('${app.path}/lib/main.dart').writeAsString('');
    await File('${app.path}/test/nested/demo_test.dart').writeAsString('');
    await File('${app.path}/pubspec.yaml').writeAsString(
      'name: demo\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
  });
  tearDown(() => root.delete(recursive: true));

  test(
    'Factory counts the selected engine test files without following links',
    () async {
      const factory = {'type': 'warp-factory', 'name': 'factory'};
      void write(String path, [String contents = '']) {
        File('${root.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(contents);
      }

      write('factory/factory.yaml', 'name: factory');
      write('tests/test_reference.py');
      write('tests/test_other.py');
      for (final member in [
        'tools',
        ...factoryDartTestPackages,
        'apps/factory_dashboard',
      ]) {
        write('$member/test/nested/sample_test.dart');
        write('$member/test/helper.dart');
        write('$member/lib/ignore_test.dart');
      }
      write('examples/extra/test/example_test.dart');
      expect(inspectCheckout(root, factory, dartFactory: false)['tests'], 2);
      expect(factoryDartTestPackages, contains('packages/factory_cli'));
      expect(inspectCheckout(root, factory)['tests'], 8);
      int? count() =>
          inspectCheckout(root, factory, dartFactory: true)['tests'] as int?;
      expect(count(), 8);
      if (!Platform.isWindows) {
        await Link(
          '${root.path}/tools/test/link',
        ).create('${root.path}/app/test');
        expect(count(), 8);
        await Directory(
          '${root.path}/tools/test',
        ).rename('${root.path}/tools/previous');
        await Link('${root.path}/tools/test').create('${root.path}/app/test');
        expect(count, throwsFormatException);
        await Link('${root.path}/tools/test').delete();
        await Link('${root.path}/tools/test').create('${root.path}/missing');
        expect(count, throwsFormatException);
      }
    },
  );
  test('inspects a nested Flutter app without running its code', () {
    final result = inspectCheckout(root, profile);
    expect(result['type'], 'flutter-app');
    expect(result['tests'], 1);
    expect(result['dependencies'], ['flutter']);
    expect(result['layout'], ['features']);
  });
  test('rejects missing required files and mismatched package names', () {
    expect(
      () => inspectCheckout(root, {...profile, 'name': 'wrong'}),
      throwsFormatException,
    );
    expect(
      () => inspectCheckout(root, {
        ...profile,
        'required': ['missing'],
      }),
      throwsFormatException,
    );
  });
  test('rejects traversal and linked package directories', () async {
    expect(
      () => packageRoot(root, {'directory': '../app'}),
      throwsFormatException,
    );
    if (!Platform.isWindows) {
      await Link('${root.path}/linked').create('${root.path}/app');
      expect(
        () => packageRoot(root, {'directory': 'linked'}),
        throwsFormatException,
      );
    }
  });
}
