import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

String filtered(Iterable<String> chunks) {
  final output = StringBuffer();
  final filter = CliOutput(output.write);
  for (final chunk in chunks) {
    filter.add(chunk);
  }
  filter.finish();
  return output.toString();
}

void main() {
  const hidden = '[redacted]';
  // tests/test_preview_privacy.py and tests/test_terminal_output.py
  test('preview and fragmented stream hide the same credentials', () {
    for (final value in [
      'Authorization: Bearer abcdef',
      'GITHUB_TOKEN=secret',
      '"password": "two words"',
      'https://user:pass@host',
      'ghp_0123456789abc',
      'API_KEY=x',
      'authorization\x1b[0m: secret',
    ]) {
      expect(filtered([value]), hidden);
      expect(filtered(value.split('')), hidden);
    }
    expect(filtered(['2 tests passed']), '2 tests passed');
  });
  test('ANSI headers and unfinished keys stay masked through EOF', () {
    for (final header in [
      '-----BEGIN RSA PRIVATE KEY-----',
      '-----BE\x1b[0mGIN RSA PRIVATE KEY-----',
    ]) {
      final input =
          'visible\n$header\nbody\n-----END RSA PRIVATE KEY-----\ndone';
      const expected = 'visible\n$hidden\n$hidden\n$hidden\ndone';
      expect(filtered([input]), expected);
      expect(filtered(input.split('')), expected);
      expect(filtered([header]), hidden);
      expect(filtered([header, '\nbody']), '$hidden\n$hidden');
    }
  });
  test('the line limit is in bytes and split records remain private', () {
    final chunks = [
      '${'x' * 4089}passwor',
      'd=secret\n',
      'x' * 65537,
      '\n-----BEGIN PRIVATE KEY-----\nprivate\n-----END PRIVATE KEY-----\n',
      'Grüße',
    ];
    expect(filtered(chunks), '${'$hidden\n' * 5}Grüße');
    expect(filtered(['ü' * 32768]), 'ü' * 32768);
    expect(filtered(['ü' * 32768, 'x']), hidden);
  });
  test('oversized records cannot swallow a key boundary', () {
    const expected = '$hidden\n$hidden\n$hidden\nsafe';
    for (final prefix in [70000, 0, 65530, 65536]) {
      final rows = [
        'x' * prefix,
        '-----BE\x1b[0',
        'mGIN RSA PRIVATE KEY-----',
        'x' * 65537,
        '\nbody\n',
        'z' * 70000,
        '-----END RSA PRIVATE KEY-----\nsafe',
      ];
      expect(filtered(rows), expected, reason: 'split at $prefix');
      expect(filtered([rows.join()]), expected, reason: 'preview at $prefix');
    }
  });
}
