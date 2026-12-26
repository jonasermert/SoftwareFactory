import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:factory_core/factory_core.dart';

void _require(bool ok, String step) {
  if (!ok) throw StateError('Desktop check failed at $step');
}

/// A private, line-oriented desktop process for disposable acceptance profiles.
/// Never include credentials, full requests or engine output in errors.
class DesktopProbe {
  DesktopProbe._(this.process, this.timeout)
    : messages = StreamIterator(
        process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      ) {
    unawaited(process.stderr.drain<void>());
    timer = Timer(const Duration(minutes: 5), () => process.kill());
  }
  final Duration timeout;
  final Process process;
  final StreamIterator<String> messages;
  late final Timer timer;

  static Future<DesktopProbe> start(File exe, Directory profile, bool trial) =>
      launch(
        [exe.absolute.path, if (trial) 'desktop'],
        profile,
        root: trial ? exe.absolute.parent.parent : null,
      );

  static Future<DesktopProbe> launch(
    List<String> command,
    Directory profile, {
    Directory? root,
    Directory? workingDirectory,
    Duration timeout = const Duration(minutes: 1),
  }) async => DesktopProbe._(
    await Process.start(
      command.first,
      command.skip(1).toList(),
      workingDirectory: (workingDirectory ?? profile).absolute.path,
      includeParentEnvironment: false,
      environment: {
        ...checkoutEnvironment(Platform.environment),
        'FACTORY_LOCAL_SIGN_IN': '1',
        'FACTORY_STATE': profile.absolute.path,
        if (root != null) 'FACTORY_ROOT': root.absolute.path,
      },
    ),
    timeout,
  );

  Future<Map> call(String route, [Map body = const {}]) =>
      expectStatus(route, 200, body);

  /// Negative probes must assert the exact refusal, never accept any error.
  Future<Map> expectStatus(
    String route,
    int status, [
    Map body = const {},
  ]) async {
    process.stdin.writeln(
      jsonEncode({'path': route, 'body': jsonEncode(body)}),
    );
    await process.stdin.flush();
    _require(await messages.moveNext().timeout(timeout), route);
    final reply = decodeUniqueJson(messages.current);
    _require(
      reply['status'] == status,
      '$route (expected $status, received ${reply['status']})',
    );
    final secret = body['password'];
    if (secret is String && secret.isNotEmpty) {
      _require(!messages.current.contains(secret), 'unexpected password echo');
    }
    return reply['body'] as Map;
  }

  Future<void> close() async {
    try {
      await process.stdin.close();
      _require(
        await process.exitCode.timeout(const Duration(seconds: 15)) == 0,
        'engine shutdown',
      );
    } finally {
      timer.cancel();
      process.kill();
      await messages.cancel();
      await process.exitCode;
    }
  }
}
