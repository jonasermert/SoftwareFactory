import 'dart:io';
import 'dart:convert';

import 'package:factory_browser/dart_contracts.dart';
import 'package:test/test.dart';

void main() {
  const titles = {'Login admin', 'Login viewer'};
  final events = [
    for (final (id, name) in ['load', 'admin', 'viewer'].indexed) ...[
      {
        'type': 'testStart',
        'test': {'id': id, 'name': 'Login $name'},
      },
      {
        'type': 'testDone',
        'testID': id,
        'result': 'success',
        'skipped': false,
        'hidden': id == 0,
      },
    ],
    {'type': 'done', 'success': true},
  ];
  test('only executed stable cases count, excluding hidden fixture steps', () {
    expect(checkNamedEvents(titles, events.map(jsonEncode)), 2);
    for (final run in [
      events.take(6),
      events.skip(2).skip(2),
      [...events.take(4), ...events.skip(2)],
      [
        ...events.take(5),
        {...events[5], 'skipped': true},
        events.last,
      ],
      [
        ...events.take(5),
        {...events[5], 'hidden': true},
        events.last,
      ],
      [
        ...events.take(1),
        {...events[1], 'result': 'error'},
        ...events.skip(2),
      ],
      [
        ...events.take(6),
        {'type': 'error'},
        events.last,
      ],
      [
        ...events.take(6),
        {...events.last, 'success': false},
      ],
      [...events, events.last],
    ]) {
      expect(
        () => checkNamedEvents(titles, run.map(jsonEncode)),
        throwsFormatException,
      );
    }
  });
  test('failed reports identify only unverified expected titles', () {
    final run = [
      events[4],
      {...events[5], 'result': 'error'},
      {
        'type': 'error',
        'error': 'private response body',
        'stackTrace':
            'package:playwright/src/page.dart 1:2  wait\n'
            'test/flutter_board_test.dart 27:26  private value\n',
      },
      ...events.take(4),
      {...events.last, 'success': false},
    ];
    expect(
      () => checkNamedEvents(titles, run.map(jsonEncode)),
      throwsA(
        isA<BrowserContractFailure>()
            .having((error) => error.unverified, 'unverified', ['Login viewer'])
            .having((error) => error.places, 'places', [
              'test/flutter_board_test.dart 27:26',
            ])
            .having(
              (error) => error.toString(),
              'error message',
              isNot(contains('private response body')),
            ),
      ),
    );
    expect(
      () => checkNamedEvents(titles, [
        ...events.take(6).map(jsonEncode),
        'private malformed event',
      ]),
      throwsA(
        isA<BrowserContractFailure>().having(
          (error) => error.toString(),
          'error message',
          isNot(contains('private malformed event')),
        ),
      ),
    );
  });
  test('missing browsers and libraries stay distinct from test failures', () {
    expect(
      missingBrowserReason('Executable doesn’t exist at /tmp/empty'),
      'Browser missing',
    );
    expect(
      missingBrowserReason('error while loading shared libraries'),
      'Absence of browser dependencies',
    );
    expect(missingBrowserReason('expected a visible heading'), isNull);
  });
  test('reject invalid browsers before reading repository state', () async {
    await expectLater(
      runFlutterContracts(Directory.systemTemp, 'any'),
      throwsFormatException,
    );
  });
}
