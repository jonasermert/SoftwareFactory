import 'dart:io';

import 'package:test/test.dart';

import '../reference_browsers.dart';

void main() {
  test('the locked driver version is available without npm', () async {
    expect(
      await playwrightVersion(),
      matches(r'^Dart Playwright \d+\.\d+\.\d+'),
    );
  });
  test('only launch a known single engine', () async {
    final calls = <String>[];
    Future<int> run(
      String app,
      List<String> args,
      Map<String, String> env,
    ) async {
      calls.add(args.last);
      return 0;
    }

    expect(await referenceBrowsers(Directory.current, run, only: 'webkit'), 0);
    expect(await referenceBrowsers(Directory.current, run, only: 'other'), 64);
    expect(calls, ['webkit']);
  });
  for (final failure in ['', 'chromium', 'firefox', 'webkit', 'spawn']) {
    test(
      'reference suite invokes each engine once with independent output ($failure)',
      () async {
        final invoked = <String>[];
        final web = Directory('web checkout');
        final status = await referenceBrowsers(web, (program, argv, env) async {
          final browser = env['FACTORY_BROWSER']!;
          invoked.add(browser);
          expect(env, {'FACTORY_BROWSER': browser});
          expect(program, Platform.resolvedExecutable);
          expect(argv, [
            'run',
            File.fromUri(
              web.absolute.uri.resolve(
                'packages/factory_browser/bin/contracts.dart',
              ),
            ).path,
            '--reference',
            browser,
          ]);
          if (failure == 'spawn' && browser == 'chromium')
            throw ProcessException(program, argv);
          return failure == browser ? 1 : 0;
        });
        expect(status, failure.isEmpty ? 0 : 1);
        expect(invoked, ['chromium', 'firefox', 'webkit']);
      },
    );
  }
}
