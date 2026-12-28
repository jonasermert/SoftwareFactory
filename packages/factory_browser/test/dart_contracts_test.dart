import 'dart:io';
import 'dart:convert';

import 'package:factory_browser/dart_contracts.dart';
import 'package:test/test.dart';
import 'package:crypto/crypto.dart';

import 'package:factory_browser/reference_board.dart';

void main() {
  test('reference server port accepts only local unprivileged ports', () {
    expect(referencePort(null), 18765);
    expect(referencePort(''), 18765);
    expect(referencePort('1024'), 1024);
    expect(referencePort('65535'), 65535);
    for (final invalid in [
      '80',
      '0',
      '1023',
      '65536',
      '18765.0',
      '0x5000',
      'test',
      '127.0.0.1:18765',
    ]) {
      expect(() => referencePort(invalid), throwsFormatException);
    }
  });
  const titles = {
    'Login': ['admin', 'viewer'],
  };
  test('diagnostics filter against the full test name and cannot pass an empty selection', () {
    expect(selectBrowserCases(titles, 'Login admin'), {
      'Login': ['admin'],
    });
    expect(selectBrowserCases(titles, 'admin|viewer'), titles);
    for (final invalid in ['', 'invalid', '[']) {
      expect(() => selectBrowserCases(titles, invalid), throwsFormatException);
    }
  });
  final events = [
    for (final (id, name) in ['load', 'admin', 'viewer'].indexed) ...[
      {
        'type': 'testStart',
        'test': {'id': id, 'name': 'Reference dashboard Login $name'},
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
    expect(checkContractEvents(titles, events.map(jsonEncode)), 2);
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
        () => checkContractEvents(titles, run.map(jsonEncode)),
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
      () => checkContractEvents(titles, run.map(jsonEncode)),
      throwsA(
        isA<BrowserContractFailure>()
            .having((error) => error.unverified, 'unverified', [
              'Reference dashboard Login viewer',
            ])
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
      () => checkContractEvents(titles, [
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
  test('all original titles have a named Dart contract', () {
    final raw = File('../../docs/contracts/browsers.json')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    // Captured from the three original suites before their retirement.
    expect(
      sha256.convert(utf8.encode(raw)).toString(),
      '0b15b5f9511b51eaf04d314c774fef38aa5e852e9d6786a848c9f77f278407f6',
    );
    final groups = jsonDecode(raw) as Map;
    const files = [
      'status',
      'terminal',
      'dashboard',
      'acceptance',
      'planning',
      'orders',
    ];
    expect(groups.length, files.length);
    for (final (index, values) in groups.values.indexed) {
      final suite = File('test/reference/${files[index]}.dart')
          .readAsStringSync();
      final matches = RegExp(r'  browserCase\(\s*"([^"]+)"').allMatches(suite);
      expect(matches.map((m) => m[1]), orderedEquals(values));
    }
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
      runDartContracts(Directory.systemTemp, 'any'),
      throwsFormatException,
    );
  });
}
