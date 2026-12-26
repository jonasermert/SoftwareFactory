import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:playwright/playwright.dart';

/// Feed the local, self-contained artifact to Chromium without opening a
/// listener, allowing arbitrary file access or bypassing the page's CSP.
Future<void> checkLayerEditor(File artifact, {String? executable}) async {
  final html = await artifact.readAsString();
  final browser = await (await Playwright.create()).chromium.launch(
    executablePath: executable,
  );
  try {
    final context = await browser.newContext(
      serviceWorkers: 'block',
      acceptDownloads: true,
    );
    try {
      const url = 'http://127.0.0.1/layers.html';
      final errors = <String>[];
      await context.routeWebSocket('**/*', (route) => route.close());
      await context.route('**/*', (route) async {
        if (route.request().url() == url && route.request().method() == 'GET') {
          await route.fulfill(
            contentType: 'text/html; charset=utf-8',
            body: html,
          );
        } else {
          errors.add('Unexpected subresource');
          await route.abort();
        }
      });
      final page = await context.newPage();
      page.setDefaultTimeout(const Duration(seconds: 12));
      page.onPageError.listen((e) => errors.add('Page error'));
      await page.goto(url);
      final box = page.getByRole('checkbox', name: 'UI → Daten', exact: true);
      await page.getByText('2 Permitted directions', exact: true).waitFor();
      if (await box.isChecked()) throw StateError('Unexpected initial rule');
      await box.check();
      await page.getByText('3 Permitted directions', exact: true).waitFor();
      final (file, _) = await (
        page.waitForDownload(),
        page.locator('#save').click(),
      ).wait;
      final path = await file.path();
      if (path == null ||
          await file.failure() != null ||
          file.suggestedFilename() != 'rules.json') {
        throw StateError('Rules download failed');
      }
      final data = jsonDecode(await File(path).readAsString());
      if (jsonEncode(data['allowed']['UI']) != '["Domain","Daten"]')
        throw StateError('Wrong exported rules');
      await page.locator('#reset').click();
      await page.getByText('2 Permitted directions', exact: true).waitFor();
      if (await box.isChecked())
        throw StateError('Reset did not restore original rules');
      final input = page.locator('#file');
      await input.setInputFiles(path);
      await page.getByText('3 Permitted directions', exact: true).waitFor();
      if (!await box.isChecked())
        throw StateError('Failed to restore exported rule');
      for (final (name, bytes) in [
        ('invalid.json', utf8.encode('{"allowed":{"UI":["unknown"]}}')),
        ('large.json', List<int>.filled(1000001, 32)),
      ]) {
        await input.setInputFiles((
          name: name,
          mimeType: 'application/json',
          buffer: bytes,
        ));
        await page
            .getByText(
              'File invalid. Previous rules are maintained.',
              exact: true,
            )
            .waitFor();
        if (!await box.isChecked())
          throw StateError('Rejected input changed rules');
        await box.uncheck();
        await page.locator('#reset').click();
        await page.getByText('3 Permitted directions', exact: true).waitFor();
        if (!await box.isChecked())
          throw StateError('Rejection changed reset point');
      }
      if (errors.isNotEmpty) throw StateError(errors.first);
    } finally {
      await context.close();
    }
  } finally {
    await browser.close();
  }
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty) {
    stderr.writeln('No arguments expected');
    exitCode = 64;
    return;
  }
  final configured = Platform.environment['FACTORY_PROBE_CHROMIUM'];
  final search = (Platform.environment['PATH'] ?? '').split(
    Platform.isWindows ? ';' : ':',
  );
  final local = search
      .where(p.isAbsolute)
      .map(
        (dir) =>
            File(p.join(dir, Platform.isWindows ? 'chromium.exe' : 'chromium')),
      )
      .where((file) => file.existsSync())
      .firstOrNull;
  await checkLayerEditor(
    File.fromUri(Platform.script.resolve('../../../docs/tools/layers.html')),
    executable: configured == 'bundled' ? null : configured ?? local?.path,
  );
  stdout.writeln(
    'Layer editor export, reset, import and invalid files passed.',
  );
}
