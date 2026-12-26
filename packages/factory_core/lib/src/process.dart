import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'process_cleanup.dart';

final class Command {
  Command(this.cwd, Iterable<String> arguments)
    : argv = List.unmodifiable(arguments) {
    if (argv.isEmpty ||
        argv.first.isEmpty ||
        argv.any((arg) => arg.contains('\x00'))) {
      throw const FormatException('Invalid command');
    }
  }

  final String cwd;
  final List<String> argv;

  Map<String, Object> toJson() => {
    'cwd': cwd,
    'argv': argv,
    'status': 'skipped',
  };
}

class Cancelled implements Exception {
  const Cancelled();
}

class Cancellation {
  final _signal = Completer<void>();
  bool get cancelled => _signal.isCompleted;
  Future<void> get whenCancelled => _signal.future;
  void cancel() {
    if (!cancelled) _signal.complete();
  }
}

typedef LogOutput = void Function(String text, {required bool isError});
typedef Executor =
    Future<int> Function(
      Command command,
      Directory directory,
      Duration remaining,
      Cancellation cancellation,
    );

/// A fixed argv and an explicit working directory keep arguments out of shells.
class LocalProcesses {
  const LocalProcesses(
    this.log, {
    this.environment,
    this.inherit = true,
    this.attach,
    this.onBytes,
  });
  final bool inherit;
  final void Function() Function(Process)? attach;
  final Map<String, String>? environment;
  final LogOutput log;

  /// Observe original chunks before UTF-8 decoding, in delivery order.
  final void Function(List<int> data, {required bool isError})? onBytes;

  Future<int> run(
    Command command,
    Directory directory,
    Duration remaining,
    Cancellation cancellation,
  ) async {
    if (cancellation.cancelled) throw const Cancelled();
    if (remaining <= Duration.zero) throw TimeoutException('deadline');
    final clock = Stopwatch()..start();
    final isolated = Platform.isLinux;
    final args = [if (isolated) '/usr/bin/setsid', ...command.argv];
    final child = await Process.start(
      args.first,
      args.skip(1).toList(),
      workingDirectory: directory.path,
      environment: environment,
      includeParentEnvironment: inherit,
    );
    void Function()? release;
    try {
      release = attach?.call(child);
    } catch (_) {
      child.kill();
      await child.exitCode;
      rethrow;
    }
    unawaited(child.stdin.close());
    var observing = true;
    Future<void> drain(Stream<List<int>> pipe, bool error) => pipe
        .map((chunk) {
          if (observing) onBytes?.call(chunk, isError: error);
          return chunk;
        })
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach((s) => log(s, isError: error));
    final done = Future.wait<dynamic>([
      child.exitCode,
      drain(child.stdout, false),
      drain(child.stderr, true),
    ]);
    try {
      final result = await Future.any([
        done,
        cancellation.whenCancelled.then<List<dynamic>>(
          (_) => throw const Cancelled(),
        ),
      ]).timeout(remaining - clock.elapsed);
      return result.first as int;
    } catch (_) {
      await terminateAndReap(child, () async {
        if (Platform.isWindows) {
          await Process.run('taskkill.exe', [
            '/T',
            '/F',
            '/PID',
            '${child.pid}',
          ]).timeout(const Duration(seconds: 5));
        } else if (isolated) {
          Process.killPid(-child.pid, ProcessSignal.sigkill);
        } else {
          await _stopChildren(child.pid);
        }
      });
      rethrow;
    } finally {
      observing = false;
      release?.call();
      if (isolated) Process.killPid(-child.pid, ProcessSignal.sigkill);
    }
  }

  Future<void> _stopChildren(int pid) async {
    final result = await Process.run('/bin/ps', ['-axo', 'pid=,ppid=']);
    final descendants = <int, List<int>>{};
    for (final line in const LineSplitter().convert(result.stdout as String)) {
      final pair = line.trim().split(RegExp(r'\s+'));
      if (pair.length == 2)
        (descendants[int.parse(pair.last)] ??= []).add(int.parse(pair.first));
    }
    void stop(int parent) {
      for (final id in descendants.remove(parent) ?? <int>[]) {
        stop(id);
        Process.killPid(id, ProcessSignal.sigkill);
      }
    }

    stop(pid);
  }
}

/// Keep credentials and overrides for the operator out of checkout tools.
Map<String, String> checkoutEnvironment(Map<String, String> source) {
  final private = RegExp(
    r'^(GH_|GITHUB_|FACTORY_|N8N_|GIT_|PYTHON)|TOKEN|PASSWORD|SECRET|API_KEY',
    caseSensitive: false,
  );
  return {
    for (final entry in source.entries)
      if (!private.hasMatch(entry.key)) entry.key: entry.value,
    'FLUTTER_SUPPRESS_ANALYTICS': 'true',
    'DART_SUPPRESS_ANALYTICS': 'true',
    'CI': 'true',
  };
}
