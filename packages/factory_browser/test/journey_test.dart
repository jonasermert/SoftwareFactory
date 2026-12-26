import 'dart:io';

import 'package:factory_browser/journey.dart';
import 'package:factory_server/factory_server.dart' show WebSnapshot;
import 'package:test/test.dart';

void main() {
  test('relative routes and keyboard whitelist', () {
    expect(journeyUrl(1234, 'users/1'), 'http://127.0.0.1:1234/probe/users/1');
    for (final value in [
      '/absolute',
      '../other',
      'https://example.invalid',
      'other#fragment',
      '%2e%2e',
      'bad?param',
    ]) {
      expect(() => journeyUrl(1234, value), throwsFormatException);
    }
    final good = {
      'route': '',
      'manifest': {},
      'keys': ['Tab'],
      'ready': 'input',
      'updated': 'input',
    };
    validateJourney(good);
    for (final changes in [
      {
        'keys': ['F12'],
      },
      {
        'manifest': {'index.html': 'short'},
      },
      {'submit': 'button'},
      {'route': '/absolute'},
    ]) {
      expect(
        () => validateJourney({...good, ...changes}),
        throwsFormatException,
      );
    }
  });
  test('missing engine, empty and different focus sequences fail', () {
    Map<String, dynamic> rows(List<String?> keys) => {
      for (final name in ['chromium', 'firefox', 'webkit'])
        name: {'focus': keys},
    };
    final engines = rows(['login', 'save']);
    expect(compareJourneys(engines)['matched'], true);
    engines['webkit'] = {
      'focus': ['save'],
    };
    expect(compareJourneys(engines)['matched'], false);
    engines.remove('webkit');
    expect(compareJourneys(engines), {
      'missing': ['webkit'],
      'matched': false,
    });
    for (final keys in <List<String?>>[
      [],
      [''],
      ['a', null],
    ]) {
      expect(compareJourneys(rows(keys))['matched'], false);
    }
  });
  test(
    'deep reload, isolated profiles, offline click and verified update in all three engines',
    () async {
      final temp = await Directory.systemTemp.createTemp('browser update ');
      addTearDown(() => temp.delete(recursive: true));
      final before = await Directory('${temp.path}/before').create();
      final after = await Directory('${temp.path}/after').create();
      await File('${before.path}/index.html').writeAsString(
        '<!doctype html><meta charset="UTF-8"><style>#offline{display:none}#offline:target{display:block}</style>'
        '<input id="ready" data-testid="login"><input data-testid="save">'
        '<a id="submit" href="#offline">Submit</a><p id="offline">Offline</p>',
      );
      await File('${after.path}/index.html')
          .writeAsString('<!doctype html><h1 id="next">Updated</h1>');
      final result = await runJourneys(before, after, {
        'route': 'users/1',
        'ready': '#ready',
        'updated': '#next',
        'keys': ['Tab', 'Tab', 'Shift+Tab'],
        'submit': '#submit',
        'offlineNotice': '#offline',
        'manifest': WebSnapshot(after).manifest,
      });
      expect(result['comparison'], {'missing': [], 'matched': true});
      for (final name in ['chromium', 'firefox', 'webkit']) {
        expect(result['engines'][name]['focus'], ['login', 'save', 'login']);
        expect(
          result['engines'][name]['firstVisitMs'],
          greaterThanOrEqualTo(0),
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 4)),
    skip:
        ['CHROMIUM', 'FIREFOX', 'WEBKIT'].every(
          (name) => Platform.environment.containsKey('FACTORY_PROBE_$name'),
        )
        ? false
        : 'Requires three browser engines',
  );
}
