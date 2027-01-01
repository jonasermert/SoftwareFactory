import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../dart_distribution.dart';

void main() {
  test(
    'native bundle requires dashboard font registrations, files and license',
    () {
      final assets = Directory.systemTemp.createTempSync('font-package-');
      addTearDown(() => assets.delete(recursive: true));
      const prefix = 'packages/factory_dashboard';
      const base = '$prefix/assets/fonts';
      File file(String name) =>
          File(p.joinAll([assets.path, ...name.split('/')]));
      final manifest = file('FontManifest.json');
      final entries = [
        for (final family in ['Geist', 'GeistMono'])
          {
            'family': '$prefix/$family',
            'fonts': [
              {'asset': '$base/$family.ttf'},
            ],
          },
      ];
      manifest.writeAsStringSync(jsonEncode(entries));
      for (final name in ['Geist.ttf', 'GeistMono.ttf', 'OFL.txt']) {
        expect(() => checkWindowsFonts(assets), throwsStateError);
        file('$base/$name')
          ..createSync(recursive: true)
          ..writeAsStringSync(name);
      }
      checkWindowsFonts(assets);
      entries.last['family'] = 'GeistMono';
      manifest.writeAsStringSync(jsonEncode(entries));
      expect(() => checkWindowsFonts(assets), throwsStateError);
    },
  );
  final bundle = Platform.environment['FACTORY_WINDOWS_ASSETS'];
  if (bundle != null) {
    test(
      'prepared Flutter Windows asset bundle',
      () => checkWindowsFonts(Directory(bundle)),
    );
  }
}
