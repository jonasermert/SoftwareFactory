import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/lab.dart';
import 'package:test/test.dart';

void main() {
  late Map<String, dynamic> request, expected;
  setUp(() {
    final fixture = jsonDecode(
      File('test/fixtures/api_cases.json').readAsStringSync(),
    )['api_compatibility'];
    request = fixture['request'];
    expected = fixture['expected'];
  });
  test('legacy snapshots, changed nullability, removed values, consumers and page retries', () {
    expect(apiCompatibility(request), expected);
  });
  test(
    'flag unresolved local and external references without following them',
    () {
      request['current']
        ..['x'] = {r'$ref': '#/x'}
        ..['y'] = {r'$ref': 'remote.json'}
        ..['z'] = {r'$ref': '#/unknown'};
      expect(apiCompatibility(request)['current']['incomplete'], [
        '#/unknown',
        '#/x',
        'remote.json',
      ]);
    },
  );
  test('support union types and newly added or removed fields', () {
    final props =
        request['current']['components']['schemas']['Note']['properties'];
    props.remove('tag');
    props['id'] = {
      'type': ['null', 'integer', 'integer'],
    };
    final changes = apiCompatibility(request)['changes'];
    expect(changes[0]['before'], isNull);
    expect(changes[0]['after']['types'], ['integer']);
    expect(changes[0]['after']['nullable'], true);
    expect(changes[1]['after'], isNull);
  });
  test('repeated delivery ids bind the full canonical payload', () {
    request['deliveries'][1][1]['v'] = 2;
    expect(() => apiCompatibility(request), throwsFormatException);
  });
  test('reject contracts that could trigger external schema loading', () {
    for (final ref in ['https://outside.invalid/x', '../other.json', 42]) {
      expect(
        () => generatorSchema({
          'openapi': '3.0.1',
          'paths': {
            'x': [
              {r'$ref': ref},
            ],
          },
        }),
        throwsFormatException,
      );
    }
    expect(
      () => generatorSchema({'openapi': '2.0', 'paths': {}}),
      throwsFormatException,
    );
  });
}
