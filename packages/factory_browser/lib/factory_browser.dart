import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:playwright/playwright.dart';

typedef Report = Map<String, dynamic>;

/// Resolve only local HTTP requests inside the virtual /demo/ mount.
File? localAsset(Directory build, String address) {
  try {
    final url = Uri.parse(address);
    if (url.scheme != 'http' ||
        url.authority != '127.0.0.1' ||
        !url.path.startsWith('/demo/'))
      return null;
    final path = Uri.decodeComponent(url.path.substring(6));
    if (path.contains('\\') ||
        path.contains(':') ||
        path.startsWith('/') ||
        path.split('/').contains('..') ||
        path.contains('\x00'))
      return null;
    final root = build.resolveSymbolicLinksSync();
    final file = File(p.join(root, path.isEmpty ? 'index.html' : path));
    if (!file.existsSync()) return null;
    final real = file.resolveSymbolicLinksSync();
    return p.isWithin(root, real) ? File(real) : null;
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

img.Image _read(Uint8List bytes) {
  final png = img.PngDecoder();
  final header = png.startDecode(bytes);
  if (header == null ||
      header.height < 1 ||
      header.width < 1 ||
      header.width > 4194304 ~/ header.height) {
    throw const FormatException('PNG dimensions');
  }
  final decoded = png.decodeFrame(0);
  if (decoded == null) throw const FormatException('PNG');
  return decoded.convert(format: img.Format.uint8, numChannels: 3);
}

/// RGB comparison matching the existing monochrome mask. The lower right
/// corner is exclusive, including on a single changed pixel.
Report compareScreenshots(Uint8List reference, Uint8List actual, File output) {
  final a = _read(reference), b = _read(actual);
  if (a.width != b.width || a.height != b.height) return {'sizeChanged': true};
  final mask = img.Image(width: a.width, height: a.height, numChannels: 1);
  int left = a.width, top = a.height, right = 0, bottom = 0, changed = 0;
  for (final pixel in a) {
    final x = pixel.x, y = pixel.y, other = b.getPixel(x, y);
    if (pixel.r == other.r && pixel.g == other.g && pixel.b == other.b)
      continue;
    changed++;
    left = min(left, x);
    top = min(top, y);
    right = max(right, x + 1);
    bottom = max(bottom, y + 1);
    mask.setPixelR(x, y, 255);
  }
  output.writeAsBytesSync(img.encodePng(mask));
  return {
    'sizeChanged': false,
    'changed': changed,
    'ratio': changed / (a.width * a.height),
    'bounds': changed == 0 ? null : [left, top, right, bottom],
  };
}

String _sha(List<int> data) => sha256.convert(data).toString();
Uint8List _readReference(Directory baseline, String name) {
  final file = File(p.join(baseline.path, name));
  if (FileSystemEntity.isLinkSync(file.path) ||
      file.lengthSync() > 32 * 1024 * 1024) {
    throw const FormatException('Baseline file');
  }
  return file.readAsBytesSync();
}

Future<Report> _focus(Page page, int width, int height) async {
  await page.keyboard.press('Tab');
  final tag = await page.evaluate('document.activeElement.tagName');
  final index = await page.evaluate(
    'Array.prototype.indexOf.call(document.querySelectorAll("*"),document.activeElement)',
  );
  final rect = await page.evaluate(
    'document.activeElement.getBoundingClientRect().toJSON()',
  );
  return {
    'tag': tag,
    'index': index,
    'visible':
        rect['width'] > 0 &&
        rect['height'] > 0 &&
        rect['bottom'] > 0 &&
        rect['top'] < height &&
        rect['right'] > 0 &&
        rect['left'] < width,
  };
}

Future<Report> _profile(
  Browser client,
  String engine,
  Directory build,
  Directory target,
  String key,
  int width,
  int height,
  String ready,
  Directory? baseline,
  Report? manifest,
  String? baselineSha256,
) async {
  final context = await client.newContext(
    viewport: (width: width, height: height),
    locale: 'en-US',
    timezoneId: 'UTC',
    serviceWorkers: 'block',
    reducedMotion: 'reduce',
    acceptDownloads: false,
  );
  try {
    final errors = <String>[], failed = <String>[];
    int bytes = 0, requests = 0;
    await context.routeWebSocket('**/*', (route) async {
      failed.add('blocked-or-missing');
      await route.close();
    });
    await context.route('**/*', (route) async {
      final file = localAsset(build, route.request().url());
      if (file != null) {
        try {
          final size = file.lengthSync();
          await route.fulfill(path: file.path);
          bytes += size;
          requests++;
          return;
        } on Exception {
          // A disappearing asset must fail the probe as well.
        }
      }
      failed.add('blocked-or-missing');
      try {
        await route.abort();
      } on Exception {
        /* Context already closed. */
      }
    });
    final page = await context.newPage().timeout(const Duration(seconds: 30));
    page.onPageError.listen((e) => errors.add('Error'));
    final clock = Stopwatch()..start();
    await page.goto(
      'http://127.0.0.1/demo/',
      waitUntil: WaitUntilState.domcontentloaded,
    );
    await page
        .locator(ready)
        .first
        .waitFor(timeout: const Duration(seconds: 15));
    clock.stop();
    await page.evaluate('document.fonts.ready');
    final picture = Uint8List.fromList(
      await page.screenshot(animations: 'disabled', caret: 'hide'),
    );
    await File(p.join(target.path, '$key.png')).writeAsBytes(picture);
    final focus = [
      for (int i = 0; i < 6; i++) await _focus(page, width, height),
    ];
    final num scrollWidth = await page.evaluate(
      'document.documentElement.scrollWidth',
    );
    final report = <String, dynamic>{
      'browser': engine,
      'version': (await client.version()).split('/').last,
      'width': width,
      'height': height,
      'screenshot': _sha(picture),
      'readyMs': (clock.elapsedMicroseconds / 1000).round(),
      'bytes': bytes,
      'requests': requests,
      'errors': errors,
      'failed': failed,
      'focus': focus,
      'overflow': scrollWidth > width,
    };
    if (baseline != null) {
      final prior = manifest![key];
      if (baselineSha256 != null) report['baselineSha256'] = baselineSha256;
      if ([
        'browser',
        'version',
        'width',
        'height',
      ].any((name) => prior[name] != report[name])) {
        throw const FormatException('Deviating browser profile');
      }
      final reference = _readReference(baseline, '$key.png');
      if (_sha(reference) != prior['screenshot'])
        throw const FormatException('Reference modified');
      report['diff'] = compareScreenshots(
        reference,
        picture,
        File(p.join(target.path, '$key-diff.png')),
      );
    }
    return report;
  } finally {
    await context.close();
  }
}

/// An explicitly local CLI for trusted builds. Serve assets through route
/// interception without binding a port or accepting a remote URL.
Future<Report> browserProbe(
  Directory build,
  Directory destination,
  String ready, {
  Directory? baseline,
  String? baselineSha256,
  String browser = 'chromium',
  String? executable,
}) async {
  final root = Directory(build.resolveSymbolicLinksSync());
  final path = p.normalize(destination.absolute.path);
  final target = Directory(
    p.join(
      Directory(p.dirname(path)).resolveSymbolicLinksSync(),
      p.basename(path),
    ),
  );
  if (p.isWithin(root.path, target.path) ||
      p.equals(root.path, target.path) ||
      localAsset(root, 'http://127.0.0.1/demo/') == null ||
      ready.trim().isEmpty) {
    throw const FormatException('Separate build and report');
  }
  if (baselineSha256 != null &&
      (baseline == null ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(baselineSha256))) {
    throw const FormatException('Expected a baseline and its SHA-256');
  }
  Report? manifest;
  if (baseline != null) {
    final origin = baseline.resolveSymbolicLinksSync();
    if (p.isWithin(origin, target.path) || p.equals(origin, target.path)) {
      throw const FormatException('Separate reference and report');
    }
    // Both profiles must refer to the very same manifest. A digest supplied
    // by the reviewer protects against replacement of both PNG and report.
    final bytes = _readReference(baseline, 'report.json');
    if (baselineSha256 != null && _sha(bytes) != baselineSha256) {
      throw const FormatException('Baseline digest mismatch');
    }
    manifest = jsonDecode(utf8.decode(bytes)) as Report;
  }
  final playwright = await Playwright.create();
  final engine = switch (browser) {
    'chromium' => playwright.chromium,
    'firefox' => playwright.firefox,
    'webkit' => playwright.webkit,
    _ => throw const FormatException('Browser'),
  };
  if (FileSystemEntity.typeSync(target.path, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw const FormatException('Report already exists');
  }
  await target.create();
  final client = await engine.launch(
    headless: true,
    executablePath: executable,
  );
  try {
    final report = <String, dynamic>{
      for (final (name, width, height) in [
        ('mobile', 390, 844),
        ('desktop', 1440, 900),
      ])
        name: await _profile(
          client,
          browser,
          root,
          target,
          name,
          width,
          height,
          ready,
          baseline,
          manifest,
          baselineSha256,
        ),
    };
    await File(p.join(target.path, 'report.json'))
        .writeAsString(const JsonEncoder.withIndent('  ').convert(report));
    return report;
  } finally {
    await client.close();
  }
}

bool visualFailure(Report report) => report.values.any(
  (r) =>
      r['errors'].isNotEmpty ||
      r['failed'].isNotEmpty ||
      r['overflow'] == true ||
      r['diff']?['sizeChanged'] == true ||
      (r['diff']?['changed'] ?? 0) > 0,
);
