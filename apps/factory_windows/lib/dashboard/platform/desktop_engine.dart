import 'dart:async';
import 'dart:convert';
import 'dart:io';

export 'package:factory_dashboard/platform/release_links.dart' show allowedGithubLink;

/// A single in-order request stream keeps each response paired with its caller.
class DesktopEngine {
  DesktopEngine(this._process)
    : _lines = StreamIterator(
        _process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      ) {
    _process.stderr.drain<void>();
  }

  final Process _process;
  Future<int> get exited => _process.exitCode;
  final StreamIterator<String> _lines;
  Future<void> _tail = Future.value();
  bool _closed = false;
  bool _authenticated = false;
  void Function()? onSessionEnd;

  Future<String> request(String path, String body) => _enqueue(path, body);

  /// Ensure a new process speaks the desktop protocol and starts signed out.
  Future<void> checkSessionBoundary() async {
    await _enqueue('snapshot', '', requireSignedOut: true);
  }

  Future<String> _enqueue(
    String path,
    String body, {
    bool requireSignedOut = false,
  }) {
    final work = _tail.then(
      (_) => _exchange(path, body, requireSignedOut: requireSignedOut),
    );
    _tail = work.then<void>((_) {}, onError: (Object _) {});
    return work;
  }

  Future<String> _exchange(
    String path,
    String body, {
    required bool requireSignedOut,
  }) async {
    if (_closed) throw StateError('Engine closed');
    late final int status;
    late final Map<String, dynamic> data;
    try {
      _process.stdin.writeln(jsonEncode({'path': path, 'body': body}));
      await _process.stdin.flush();
      if (!await _lines.moveNext().timeout(const Duration(seconds: 45))) {
        throw StateError('Engine connection terminated');
      }
      final response = jsonDecode(_lines.current) as Map<String, dynamic>;
      status = response['status'] as int;
      data = response['body'] as Map<String, dynamic>;
      if (requireSignedOut &&
          (status != 401 ||
              !const {'setup', 'login'}.contains(data['error']) ||
              !data.keys.every(
                const {'error', 'localTools', 'signIn'}.contains,
              ) ||
              (data.containsKey('localTools') &&
                  data['localTools'] is! bool))) {
        throw StateError('Unexpected desktop session response');
      }
    } catch (_) {
      close();
      rethrow;
    }
    if (status == 409) return 'conflict';
    if (data['sid'] != null) _authenticated = true;
    if (data['signedOut'] == true || (status == 401 && _authenticated)) {
      _authenticated = false;
      onSessionEnd?.call();
    }
    if (status == 400 &&
        path == 'overview' &&
        (jsonDecode(body) as Map)['action'] == 'cli') {
      return jsonEncode(data);
    }
    if (status >= 400 &&
        status != 401 &&
        !const {'account', 'setup', 'login'}.contains(path)) {
      throw StateError('Factory request failed ($status)');
    }
    return jsonEncode(data);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _process.stdin.close().catchError((_) {});
    _lines.cancel();
    _process.exitCode.timeout(
      const Duration(seconds: 3),
      onTimeout: () {
        _process.kill();
        return -1;
      },
    );
  }
}
