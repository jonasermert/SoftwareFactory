import 'dart:convert';

import 'package:factory_core/public_status.dart';
import 'package:test/test.dart';

void main() {
  const sample = {
    'at': '2026-12-19T13:00:00+00:00',
    'components': {'api': true, 'scheduler': null},
    'stored': false,
    'incidents': [
      {'component': 'api', 'start': 100, 'end': null},
    ],
  };
  test(
    'public observations preserve nullable probes and ongoing incidents',
    () {
      for (final stamp in [
        '2026-12-19T13:00:00Z',
        '2026-12-19T14:00:00.000+01:00',
        sample['at'],
      ]) {
        final observation = {...sample, 'at': stamp};
        expect(decodePublicStatus(jsonEncode(observation)), observation);
      }
    },
  );

  test('reject malformed or ambiguous status data before rendering', () {
    const incident = {'component': 'api', 'start': 100};
    for (final fields in [
      {'at': '2026-02-29T13:00:00Z'},
      {'at': '2026-12-19T25:00:00Z'},
      {
        'components': {'api': 1},
      },
      {'stored': 'yes'},
      {
        'incidents': [incident, incident],
      },
      {
        'incidents': [
          {...incident, 'end': 99},
        ],
      },
      {
        'incidents': [
          {...incident, 'start': 253402300800},
        ],
      },
      {
        'history': {
          'api': {
            '2026-02-29': [1, 1],
          },
        },
      },
      {
        'bulletins': [
          {'component': 'api', 'published': null},
        ],
      },
      for (final pair in [
        [1],
        [1, 0],
        [1, 2, 3],
        [-1, 2],
        [1, 9007199254740991],
        ['1', 2],
      ])
        {
          'history': {
            'api': {'2026-12-19': pair},
          },
        },
    ]) {
      expect(
        () => decodePublicStatus(jsonEncode({...sample, ...fields})),
        throwsFormatException,
      );
    }
    final duplicate = jsonEncode(
      sample,
    ).replaceFirst('"api":true', '"api":false,"api":true');
    expect(() => decodePublicStatus(duplicate), throwsFormatException);
  });
}
