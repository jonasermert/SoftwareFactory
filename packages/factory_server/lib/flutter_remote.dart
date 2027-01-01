/// Passes a Flutter command to the container that owns the SDK. The process
/// behaves like Flutter itself, so every caller can keep using the PATH.
/// `infrastructure/flutter/runner.dart` describes the protocol.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const flutterSocket = '/flutter/run.sock';

/// Same code as a missing service in sysexits.
const flutterUnavailable = 69;

Future<int> remoteFlutter(
  List<String> args, {
  String socket = flutterSocket,
  String? folder,
  required void Function(List<int> data, {required bool isError}) output,
}) async {
  int fail(String message) {
    output(utf8.encode('$message\n'), isError: true);
    return flutterUnavailable;
  }

  final Socket server;
  try {
    server = await Socket.connect(
      InternetAddress(socket, type: InternetAddressType.unix),
      0,
      timeout: const Duration(seconds: 10),
    );
  } on Exception {
    return fail(
      'The Flutter container does not answer. Check docker compose -f compose/compose.dart.yaml ps.',
    );
  }
  try {
    server.writeln(
      jsonEncode({'folder': folder ?? Directory.current.path, 'args': args}),
    );
    var pending = Uint8List(0);
    await for (final bytes in server) {
      pending = Uint8List.fromList([...pending, ...bytes]);
      var at = 0;
      while (pending.length - at >= 5) {
        final size = ByteData.sublistView(pending, at + 1, at + 5).getUint32(0);
        if (pending.length - at < 5 + size) break;
        final data = Uint8List.sublistView(pending, at + 5, at + 5 + size);
        switch (pending[at]) {
          case 1 || 2:
            output(data, isError: pending[at] == 2);
          case 3 when size == 1:
            return data.single;
          default:
            return fail('The Flutter container sent an invalid answer.');
        }
        at += 5 + size;
      }
      pending = Uint8List.fromList(Uint8List.sublistView(pending, at));
      if (pending.length > 16 * 1024 * 1024)
        return fail('The Flutter container sent an invalid answer.');
    }
    return fail('The Flutter container stopped before the command finished.');
  } on SocketException {
    return fail('The Flutter container stopped before the command finished.');
  } finally {
    server.destroy();
  }
}
