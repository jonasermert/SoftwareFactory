import 'dart:convert';

import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

void main() {
  late Map<String, dynamic> request, source, target;
  setUp(() {
    source = {
      'title': 'Hi {name}',
      'save': 'Save',
      '@title': {
        'placeholders': {
          'name': {'type': 'String'},
        },
      },
    };
    target = {
      'title': 'Hallo {name}',
      '@title': {
        'placeholders': {
          'name': {'type': 'String'},
        },
      },
    };
    request = {
      'packages': {
        'app': {
          'l10n': {'template-arb-file': 'app_en.arb'},
          'files': {
            'lib/l10n/app_en.arb': source,
            'lib/l10n/app_de.arb': target,
          },
        },
      },
      'instant': '2026-03-29T23:30:00+00:00',
      'zones': ['UTC', 'Europe/Berlin', 'Asia/Kathmandu'],
      'amount': '1234.565',
      'locale': 'de-DE',
      'decimals': 2,
      'state': ['state-hash', 'state-hash'],
    };
  });

  Map report() => reviewTranslations(
    request,
  )['packages']['app']['translations']['lib/l10n/app_de.arb'];

  test(
    'decimal rounding uses half up and keeps the sign of a negative zero',
    () {
      expect(reviewTranslations(request), containsPair('display', '1.234,57'));
      for (final (String raw, int precision, String rounded) in [
        ('2.345', 2, '2.35'),
        ('-2.5', 0, '-3'),
        ('-0.001', 2, '-0.00'),
        ('1e-4', 4, '0.0001'),
      ]) {
        request
          ..['amount'] = raw
          ..['decimals'] = precision;
        expect(reviewTranslations(request)['rounded'], rounded);
      }
    },
  );
  test('convert the same instant to summer time and fractional offsets', () {
    expect(reviewTranslations(request)['times'], {
      'UTC': '2026-03-29T23:30:00+00:00',
      'Europe/Berlin': '2026-03-30T01:30:00+02:00',
      'Asia/Kathmandu': '2026-03-30T05:15:00+05:45',
    });
  });
  test('missing messages and plurals are checked per package', () {
    target['count'] = '{count, plural, one{one}}';
    expect(report(), containsPair('missing', ['save']));
    expect(report()['noOther'], ['count']);
    expect(report()['extra'], ['count']);
  });
  test('both placeholder declarations and actual usage matter', () {
    expect(report()['parameters'], isEmpty);
    target['title'] = 'Hallo';
    expect(report()['parameters'], ['title']);
    target['title'] = 'Hallo {name}';
    target['@title']['placeholders']['name']['type'] = 'int';
    expect(report()['parameters'], ['title']);
  });
  test('preservation requires a matching nonempty state', () {
    expect(reviewTranslations(request)['preserved'], isTrue);
    request['state'][1] = 'changed';
    expect(reviewTranslations(request)['preserved'], isFalse);
    request['state'] = ['', ''];
    expect(reviewTranslations(request)['preserved'], isFalse);
  });
  test('reject invalid precision, amounts, zones and missing offsets', () {
    for (final invalid in [
      {'amount': 'NaN'},
      {'amount': '1e28'},
      {'decimals': 5},
      {'decimals': true},
      {'instant': '2026-03-29T23:30:00'},
      {
        'zones': ['Unknown/Zone'],
      },
    ]) {
      expect(
        () => reviewTranslations({...request, ...invalid}),
        throwsA(anything),
      );
    }
  });
  test(
    'RTL findings retain only scalar offsets, icon ids and reading order',
    () {
      final sample = <String, dynamic>{
        'text': 'طلب ٥١-٢١',
        'icons': [
          {'id': 'back', 'directional': true, 'rtl': 'left', 'ltr': 'left'},
        ],
        'expectedOrder': ['back', 'title'],
        'actualOrder': ['title', 'back'],
      };
      request['directions'] = [sample];
      final finding = reviewTranslations(request)['directions'].single;
      expect(finding, {
        'mixed': true,
        'spans': [
          {'start': 4, 'end': 9, 'check': 'inspect-bidi'},
        ],
        'unmirrored': ['back'],
        'unexpectedOrder': true,
      });
      expect(jsonEncode(finding), isNot(contains('٥١')));
      sample['text'] = 'طلب \u2066123.50\u2069';
      expect(directionChecks(sample)['spans'], isEmpty);
      sample['text'] = '🙂א 55/11 \u20682\u2069';
      expect(directionChecks(sample)['spans'], [
        {'start': 3, 'end': 8, 'check': 'inspect-bidi'},
      ]);
      sample['text'] = '123 ABC';
      expect(directionChecks(sample)['mixed'], isFalse);
    },
  );
}
