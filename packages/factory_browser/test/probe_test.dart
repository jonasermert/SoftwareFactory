import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_browser/factory_browser.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root, build;
  late File index;
  Directory target(String name) => Directory(p.join(root.path, name));
  setUp(() async {
    root = await Directory.systemTemp.createTemp('browser ');
    build = target('build')..createSync();
    index = File(p.join(build.path, 'index.html'))..createSync();
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('only files in the local demo mount are served', () {
    const base = 'http://127.0.0.1/demo/';
    final other = File(p.join(root.path, 'other'))..createSync();
    final nested = File(p.join(build.path, 'a b.png'))..createSync();
    expect(localAsset(build, base)?.path, index.resolveSymbolicLinksSync());
    expect(
      localAsset(build, '${base}a%20b.png?v=7')?.path,
      nested.resolveSymbolicLinksSync(),
    );
    for (final address in [
      '${base}%2e%2e/other',
      '${base}..%2fother',
      '${base}%5c..%5cother',
      'https://external.invalid/demo/',
      'http://127.0.0.1:8080/demo/',
      'http://user@127.0.0.1/demo/',
      '${base}missing',
    ]) {
      expect(localAsset(build, address), isNull, reason: address);
    }
    if (!Platform.isWindows) {
      Link(p.join(build.path, 'outside')).createSync(other.path);
      expect(localAsset(build, '${base}outside'), isNull);
    }
  });
  test(
    'separate report required without overwriting existing folders',
    () async {
      for (final path in [build, target('build/new'), root]) {
        await expectLater(
          browserProbe(build, path, 'button'),
          throwsFormatException,
        );
      }
      await expectLater(
        browserProbe(build, target('new'), 'button', browser: 'other'),
        throwsFormatException,
      );
      expect(target('new').existsSync(), isFalse);
    },
  );
  test('pixel bounds, ratio and monochrome mask match the original probe', () {
    final image = img.Image(width: 20, height: 10)
      ..clear(img.ColorRgb8(255, 255, 255));
    final a = img.encodePng(image), out = File(p.join(root.path, 'diff.png'));
    expect(compareScreenshots(a, a, out)['changed'], 0);
    image.setPixelRgb(3, 4, 255, 100, 0);
    final diff = compareScreenshots(a, img.encodePng(image), out);
    expect(diff, {
      'sizeChanged': false,
      'bounds': [3, 4, 4, 5],
      'changed': 1,
      'ratio': 1 / 200,
    });
    final mask = img.decodePng(out.readAsBytesSync())!;
    expect(mask.getPixel(3, 4).r, 255);
    expect(mask.getPixel(4, 4).r, 0);
    expect(
      compareScreenshots(a, img.encodePng(img.Image(width: 4, height: 4)), out),
      {'sizeChanged': true},
    );
  });
  test('a pinned report cannot be replaced or written into', () async {
    final baseline = target('base')..createSync();
    File(p.join(baseline.path, 'report.json')).writeAsStringSync('{}');
    for (final (base, pin, output) in [
      (null, 'a' * 64, 'missing'),
      (baseline, 'short', 'bad'),
      (baseline, 'a' * 64, 'modified'),
      (baseline, null, 'base/output'),
    ]) {
      await expectLater(
        browserProbe(
          build,
          target(output),
          'button',
          baseline: base,
          baselineSha256: pin,
        ),
        throwsFormatException,
      );
      expect(target(output).existsSync(), false);
    }
  });
  for (final browser in ['chromium', 'firefox', 'webkit']) {
    final exe = Platform.environment['FACTORY_PROBE_${browser.toUpperCase()}'];
    test(
      'real $browser localizes a shifted button and rejects a substituted reference pair',
      () async {
        void position(int x) => index.writeAsStringSync(
          '<!doctype html><button aria-label="OK" style="position:absolute;appearance:none;'
          'background:#123456;border:none;padding:0;border-radius:0;'
          'width:80px;height:32px;top:32px;left:${x}px"></button>',
        );
        final base = target('source');
        Future<Report> run(String out, [String? digest]) => browserProbe(
          build,
          target(out),
          'button',
          browser: browser,
          executable: exe == 'bundled' ? null : exe,
          baseline: digest == null ? null : base,
          baselineSha256: digest,
        );
        position(24);
        await run('source');
        final digest = sha256
            .convert(File(p.join(base.path, 'report.json')).readAsBytesSync())
            .toString();
        final same = await run('copy', digest);
        expect(visualFailure(same), false);
        position(36);
        final drift = await run('shift', digest);
        expect(visualFailure(drift), true);
        for (final key in ['mobile', 'desktop']) {
          expect(drift[key]['baselineSha256'], digest);
          expect(drift[key]['diff']['bounds'], [24, 32, 116, 64]);
          expect(drift[key]['diff']['changed'], 768);
        }
        for (final name in ['desktop.png', 'mobile.png', 'report.json']) {
          File(p.join(root.path, 'shift', name))
              .copySync(p.join(base.path, name));
        }
        await expectLater(run('replaced', digest), throwsFormatException);
        expect(target('replaced').existsSync(), false);
      },
      timeout: const Timeout(Duration(minutes: 3)),
      skip: exe == null ? 'Optional $browser engine' : false,
    );
    test(
      'real $browser detects focus, visual drift, blocked origins and tampering',
      () async {
        void render(
          String color, [
          String extra = '',
        ]) => index.writeAsStringSync(
          '<!doctype html><style>body{background:$color}</style><button>OK</button><button>Reset</button>$extra',
        );
        Future<Report> run(String folder, [Directory? base]) => browserProbe(
          build,
          target(folder),
          'button',
          browser: browser,
          executable: exe == 'bundled' ? null : exe,
          baseline: base,
        );
        render('white');
        final base = target('base');
        final first = await run('base');
        expect(visualFailure(first), false);
        expect(first['mobile']['focus'][0]['tag'], 'BUTTON');
        expect(first['mobile']['focus'][0]['visible'], true);
        expect(first['mobile']['focus'], hasLength(6));
        expect(first['desktop']['failed'], isEmpty);
        expect(first['desktop']['bytes'], index.lengthSync());
        expect(first['desktop']['requests'], 1);
        final same = await run('same', base);
        expect(same['mobile']['diff']['changed'], 0);
        expect(visualFailure(same), false);
        render(
          'orange',
          '<img src="https://external.invalid/block"><div style="width:1600px">overflow</div>',
        );
        final changed = await run('changed', base);
        expect(changed['desktop']['diff']['changed'], greaterThan(0));
        expect(changed['desktop']['failed'], contains('blocked-or-missing'));
        expect(changed['mobile']['overflow'], true);
        expect(visualFailure(changed), true);
        File(p.join(base.path, 'mobile.png')).writeAsStringSync('invalid');
        await expectLater(run('tampered', base), throwsFormatException);
      },
      timeout: const Timeout(Duration(minutes: 3)),
      skip: exe == null ? 'Optional $browser engine' : false,
    );
  }
}
