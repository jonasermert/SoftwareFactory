import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'desktop_engine.dart';

/// Each authenticated UI gets the transport of exactly one child process.
/// A new child never receives queued calls from its predecessor.
class DesktopRuntime extends ChangeNotifier {
  DesktopRuntime(
    this.startProcess,
    this.folder, {
    this.retryDelay = const Duration(seconds: 1),
  });
  final Future<Process> Function(String) startProcess;
  final Duration retryDelay;
  String folder;
  DesktopEngine? engine;
  int revision = 0;
  int restarts = 0;
  bool failed = false;
  bool _disposed = false;
  int _generation = 0;
  final _crashes = <DateTime>[];

  Future<DesktopEngine> _open(String path) async {
    final process = await startProcess(path);
    final next = DesktopEngine(process);
    try {
      await next.checkSessionBoundary();
      return next;
    } catch (_) {
      next.close();
      rethrow;
    }
  }

  void _activate(DesktopEngine next) {
    final previous = engine;
    engine = next;
    failed = false;
    next.onSessionEnd = () {
      if (!_disposed && engine == next) {
        revision++;
        notifyListeners();
      }
    };
    next.exited.then((_) {
      if (_disposed || engine != next) return;
      engine = null;
      next.close();
      _restart();
    });
    previous?.close();
    revision++;
    notifyListeners();
  }

  Future<void> start() async {
    if (engine != null || _disposed) return;
    _crashes.clear();
    failed = false;
    final token = ++_generation;
    notifyListeners();
    try {
      final next = await _open(folder);
      if (token != _generation || _disposed) {
        next.close();
        return;
      }
      _activate(next);
    } catch (_) {
      if (token != _generation || _disposed) return;
      failed = true;
      notifyListeners();
    }
  }

  Future<void> _restart() async {
    final token = ++_generation;
    notifyListeners();
    while (!_disposed && token == _generation) {
      final now = DateTime.now();
      _crashes.removeWhere(
        (at) => now.difference(at) >= const Duration(minutes: 1),
      );
      if (_crashes.length >= 3) {
        failed = true;
        notifyListeners();
        return;
      }
      _crashes.add(now);
      restarts++;
      await Future<void>.delayed(retryDelay * _crashes.length);
      if (_disposed || token != _generation) return;
      try {
        final next = await _open(folder);
        if (token != _generation || _disposed) {
          next.close();
          return;
        }
        _activate(next);
        return;
      } catch (_) {
        /* Retry startup only. */
      }
    }
  }

  Future<void> switchFolder(String path, File preference) async {
    if (_disposed || engine == null) throw StateError('Engine not ready');
    if (!Directory(path).existsSync()) throw StateError('Folder missing');
    final target = Directory(path).resolveSymbolicLinksSync();
    try {
      final current = Directory(folder).resolveSymbolicLinksSync();
      if (target == current ||
          FileSystemEntity.identicalSync(target, current)) {
        return;
      }
    } on FileSystemException {
      // The original drive may have disappeared while its process was alive.
      // A reachable replacement can still pass the normal handshake.
    }
    final session = revision;
    final generation = _generation;
    final next = await _open(target);
    try {
      // A slow launch must not replace a more recent profile or cross a
      // sign-out or crash that happened while the new engine was starting.
      if (_disposed ||
          engine == null ||
          revision != session ||
          generation != _generation) {
        throw StateError('Session closed');
      }
      preference.parent.createSync(recursive: true);
      final random = Random.secure();
      final suffix = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final temp = File('${preference.path}.$suffix.tmp')
        ..createSync(exclusive: true);
      try {
        temp.writeAsStringSync(target, flush: true);
        temp.renameSync(preference.path);
      } finally {
        if (temp.existsSync()) temp.deleteSync();
      }
    } catch (_) {
      next.close();
      rethrow;
    }
    folder = target;
    _generation++;
    _crashes.clear();
    _activate(next);
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    engine?.close();
    super.dispose();
  }
}
