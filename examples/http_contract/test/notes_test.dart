import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:factory_http_contract/note.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const sample = Note('Draft', 'draft');

Future<void> withServer(
    List<int> codes, Future<void> Function(Notes source) check,
    {Map<String, dynamic>? payload, bool legacy = false}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  var count = 0;
  server.listen((request) async {
    final response = request.response;
    response.statusCode = count < codes.length ? codes[count] : 500;
    count++;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(payload ?? sample.toJson()));
    await response.close();
  });
  try {
    await check(legacy ? LegacyNotes(server.port) : LocalNotes(server.port));
    expect(count, codes.length);
  } finally {
    await server.close(force: true);
  }
}

Future<void> contract(Notes source) async {
  final value = await source.read();
  expect(value.toJson(), sample.toJson());
  expect(value.status, Status.draft);
  expect(value.tag, isNull);
}

/// Frozen v1 consumer. It has no dependency on the current JSON decoder.
class LegacyNotes implements Notes {
  LegacyNotes(this.port);
  final int port;
  @override
  Future<Note> read() async {
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    try {
      final request = await client.getUrl(Uri.http('127.0.0.1:$port', '/note'));
      request.followRedirects = false;
      final response = await request.close();
      if (response.statusCode != 200) throw const HttpException('Unavailable');
      final data = jsonDecode(await utf8.decoder.bind(response).join());
      if (data
          case {'title': final String title, 'status': final String status}) {
        return Note(title, status);
      }
      throw const FormatException('Missing v1 field');
    } finally {
      client.close(force: true);
    }
  }
}

void main() {
  final versions =
      jsonDecode(File('test/notes_versions.json').readAsStringSync()) as Map;
  for (final legacy in [true, false]) {
    test(
        'v${legacy ? 1 : 2} consumer rejects key rename, accepts additive change and rollback',
        () => HttpOverrides.runZoned(() async {
              for (final key in ['v1', 'breaking', 'v2', 'v1']) {
                await withServer([200], (source) async {
                  if (key == 'breaking') {
                    await expectLater(source.read(), throwsFormatException);
                  } else {
                    final note = await source.read();
                    expect(note.title, 'Draft');
                    expect(note.status, Status.draft);
                    expect(note.tag, !legacy && key == 'v2' ? 'local' : null);
                  }
                }, payload: versions[key], legacy: legacy);
              }
            }, createHttpClient: (_) => HttpClientWithoutOverrides.create()));
  }
  test('versioned note fixtures round-trip without fabricating fields', () {
    for (final key in ['v1', 'v2', 'future']) {
      final data = versions[key];
      final note = Note.fromJson(data);
      expect(note.toJson(), data);
      if (key == 'future') expect(note.status, Status.unknown);
    }
    expect(() => Note.fromJson({...sample.toJson(), 'tag': 1}),
        throwsFormatException);
  });

  test('unknown enum survives a round trip', () {
    final raw = {'title': 'A', 'status': 'future'};
    final value = Note.fromJson(raw);
    expect(value.status, Status.unknown);
    expect(value.toJson(), raw);
  });
  test('memory contract', () => contract(const MemoryNotes(sample)));
  test(
      'loopback contract',
      () => HttpOverrides.runZoned(
            () => withServer([200], contract),
            createHttpClient: (_) => HttpClientWithoutOverrides.create(),
          ));

  for (final codes in [
    [200],
    [503, 200],
    [422],
    [503, 503],
    [500],
    [302]
  ]) {
    testWidgets('loopback response $codes', (tester) async {
      final result = Completer<Note>();
      await tester.pumpWidget(MaterialApp(home: NoteView(result.future)));
      expect(find.text('Load'), findsOneWidget);
      await tester.runAsync(() => HttpOverrides.runZoned(
            () => withServer(codes, (source) async {
              try {
                result.complete(await source.read());
              } catch (error, stack) {
                result.completeError(error, stack);
              }
            }),
            createHttpClient: (_) => HttpClientWithoutOverrides.create(),
          ));
      await tester.pump();
      await tester.pump();
      expect(
          find.text(codes.last == 422
              ? 'Invalid note'
              : codes.last == 200
                  ? 'Draft'
                  : 'Not available'),
          findsOneWidget);
    });
  }
}

class HttpClientWithoutOverrides extends HttpOverrides {
  static HttpClient create() =>
      HttpClientWithoutOverrides().createHttpClient(null);
}
