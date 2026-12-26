// An isolated runner for the dispatch protocol tests. The web adapter reads
// the same bytes via loopback that the file adapter reads from disk.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

Future<void> main(List<String> args) async {
  final request = jsonDecode(await File(args.single).readAsString()) as Map;
  final source = File('fixture.bin');
  List<int> bytes;
  if (request['target'] == 'web') {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    try {
      server.listen((req) async {
        req.response.add(await source.readAsBytes());
        await req.response.close();
      });
      final req = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/'),
      );
      bytes = await (await req.close()).fold<List<int>>(
        [],
        (a, b) => a..addAll(b),
      );
    } finally {
      client.close(force: true);
      await server.close(force: true);
    }
  } else {
    bytes = await source.readAsBytes();
  }
  if (sha256.convert(bytes).toString() != request['fixture'] ||
      request.containsKey('targets') ||
      (request['steps'] as List).cast<Map>().any(
        (s) => s.containsKey('expected'),
      ) ||
      Platform.environment.containsKey('FACTORY_DART_SELF_CHECK'))
    exit(3);
  final action = request['steps'].first['action'];
  if (action == 'timeout')
    await Future<void>.delayed(const Duration(seconds: 10));
  if (action == 'corrupt') source.writeAsStringSync('changed');
  if (action == 'wrongTarget') request['target'] = 'desktop';
  if (action == 'replay') request['nonce'] = 'previous';
  if (action == 'flood') {
    stdout.write('z' * 70000);
    return;
  }
  if (action == 'fail') {
    stderr.writeln('private-log');
    exit(7);
  }
  final fixture = jsonDecode(utf8.decode(bytes)) as Map;
  stdout.write(
    jsonEncode({
      for (final key in ['api', 'commit', 'target', 'nonce', 'fixture'])
        key: request[key],
      'steps': [
        for (final step in request['steps'])
          [step['name'], fixture[step['action']] ?? 'unknown'],
      ],
    }),
  );
}
