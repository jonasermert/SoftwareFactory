import 'dart:io';

import 'package:test/test.dart';

import 'flutter_browsers.dart';

void main() {
  test(
    'full acceptance refuses empty, missing, relative and duplicate engines',
    () {
      final root = Directory.systemTemp.createTempSync('engine-list-');
      addTearDown(() => root.deleteSync(recursive: true));
      final paths = <String, String>{};
      expect(() => requiredBrowsers(paths), throwsStateError);
      for (final engine in ['CHROMIUM', 'FIREFOX', 'WEBKIT']) {
        final file = File('${root.path}/$engine')..createSync();
        paths['FACTORY_PROBE_$engine'] = file.absolute.path;
      }
      expect(requiredBrowsers(paths).keys, ['chromium', 'firefox', 'webkit']);
      expect(
        requiredBrowsers({...paths, 'FACTORY_WEB_ENGINE': 'webkit'}).keys,
        ['webkit'],
      );
      expect(
        () => requiredBrowsers({...paths, 'FACTORY_WEB_ENGINE': 'unknown'}),
        throwsStateError,
      );
      final shard = {
        'FACTORY_WEB_ENGINE': 'firefox',
        'FACTORY_PROBE_FIREFOX': paths['FACTORY_PROBE_FIREFOX']!,
      };
      expect(requiredBrowsers(shard), {
        'firefox': paths['FACTORY_PROBE_FIREFOX'],
      });
      expect(
        () => requiredBrowsers({...shard, 'FACTORY_WEB_ENGINE': 'webkit'}),
        throwsStateError,
      );
      expect(
        () => requiredBrowsers({
          'FACTORY_PROBE_FIREFOX': paths['FACTORY_PROBE_FIREFOX']!,
        }),
        throwsStateError,
      );
      for (final invalid in [
        'relative',
        '${root.path}/missing',
        paths['FACTORY_PROBE_FIREFOX']!,
      ]) {
        expect(
          () => requiredBrowsers({...paths, 'FACTORY_PROBE_WEBKIT': invalid}),
          throwsStateError,
        );
      }
    },
  );
}
