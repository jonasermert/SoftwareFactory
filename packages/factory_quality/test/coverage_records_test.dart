// Record and counter cases from tests/test_evidence.py.
import 'package:factory_quality/factory_quality.dart';
import 'package:test/test.dart';

String report(int size, int hits) => [
  'SF:lib/a.dart',
  for (var n = 1; n <= size; n++) 'DA:$n,${n <= hits ? 1 : 0}',
  'LF:$size',
  'LH:$hits',
  'end_of_record',
  '',
].join('\n');

void main() {
  test('validate each repeated source before merging line hits', () {
    final first = report(2, 1);
    const second =
        'TN:repeat\nSF:lib/a.dart\nDA:2,1,checksum\n'
        'BRDA:2,0,0,1\nBRF:1\nBRH:1\nLH:1\nLF:1\nend_of_record\n';
    for (final data in [
      first + second,
      second + first,
      first + second + first,
    ]) {
      expect(coverageSummary(data, 100), {
        'covered': 2,
        'total': 2,
        'percent': 100.0,
        'minimum': 100,
        'passed': true,
      });
    }
    expect(
      () => coverageSummary(first.replaceFirst('LH:1', 'LH:2') + second, 0),
      throwsFormatException,
    );
  });

  test('reject malformed, conflicting and misplaced totals', () {
    final data = report(2, 1);
    for (final malformed in [
      'LF:2\n$data',
      '${data}LH:1\n',
      for (final totals in [
        'LF:3',
        'LH:2',
        'LF:2\nLF:2',
        'LH:1\nLH:1',
        'LF:-2',
        'LH:',
        'LH:+1',
        'LF:2.0',
        'LH:1,2',
      ])
        data.replaceFirst('LF:2\nLH:1', totals),
    ]) {
      expect(
        () => coverageSummary(malformed, 0),
        throwsFormatException,
        reason: malformed,
      );
    }
  });

  test('every hit count through twelve lines and omitted misses', () {
    for (var size = 1; size <= 12; size++) {
      for (var hits = 0; hits <= size; hits++) {
        final data = report(size, hits);
        final result = coverageSummary(data, 75);
        expect(result['passed'], 4 * hits >= 3 * size, reason: data);
        expect(result['total'], size);
        expect(result['covered'], hits);
        if (hits > 0 && hits < size) {
          expect(
            () => coverageSummary(data.replaceFirst('DA:$size,0\n', ''), 0),
            throwsFormatException,
            reason: data,
          );
        }
      }
    }
  });

  test(
    'reference percentages round ties to even without changing the gate',
    () {
      for (final (hits, expected) in [
        (1, 3.12),
        (3, 9.38),
        (5, 15.62),
        (31, 96.88),
      ]) {
        expect(coverageSummary(report(32, hits), 0)['percent'], expected);
      }
      final near = coverageSummary(report(4004, 3203), 80);
      expect(near['passed'], false);
      expect(near['percent'], 80.0);
    },
  );
}
