import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_reports/lab.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  const profile = {
    '/notes': [1, 2],
  };
  const digest =
      '65bba6bc40b2c3f6a7a723a32089526222cc800a14d2ec92183ad1dddbd9471c';
  late HttpClient client;
  setUp(() => client = HttpClient()..findProxy = (_) => 'DIRECT');
  tearDown(() => client.close(force: true));

  Future<int?> read(
    Uri url,
    String key, {
    String? host,
    String path = '/notes',
    int status = 200,
  }) async {
    final r = await client.getUrl(url.resolve(path));
    r.headers.set('Authorization', 'Bearer $key');
    if (host != null) r.headers.set('Host', host);
    final response = await r.close();
    expect(response.statusCode, status);
    final body = await utf8.decoder.bind(response).join();
    if (status != 200) {
      expect(response.headers.value('X-Visit'), isNull);
      return null;
    }
    expect(response.headers.value('X-Fixture'), digest);
    expect(body, '[1, 2]');
    return int.parse(response.headers.value('X-Visit')!);
  }

  test(
    'concurrent adapters have separate hosts, credentials and visit counts',
    () async {
      expect(journeyDigest(profile), digest);
      final credentials = Completer<String>();
      final report = await exerciseJourneys<List<int?>>(profile, digest, {
        'web': (origin, key) async {
          final other = await credentials.future.timeout(
            const Duration(seconds: 3),
          );
          await read(origin, other, status: 403);
          await read(origin, key, host: 'outside.invalid', status: 403);
          await read(origin, key, path: '/missing', status: 404);
          return [await read(origin, key), await read(origin, key)];
        },
        'desktop': (origin, key) async {
          credentials.complete(key);
          return [await read(origin, key)];
        },
      });
      expect(report, {
        'web': [1, 2],
        'desktop': [1],
      });
    },
  );
  test('reject drift and invalid adapter counts before binding', () async {
    Future<int> probe(Uri uri, String key) async => fail('unexpected request');
    for (final n in [0, 1, 9]) {
      await expectLater(
        exerciseJourneys<int>(profile, n == 1 ? '0' * 64 : digest, {
          for (var i = 0; i < n; i++) '$i': probe,
        }),
        throwsA(isA<Denied>()),
      );
    }
  });
  test('close every endpoint even when an adapter fails', () async {
    late Uri uri;
    await expectLater(
      exerciseJourneys<int>(profile, digest, {
        'web': (origin, key) async {
          uri = origin;
          throw StateError('failed adapter');
        },
      }),
      throwsStateError,
    );
    await expectLater(client.getUrl(uri), throwsA(isA<SocketException>()));
  });
}
