import 'dart:async';

class ResourceProbe {
  ResourceProbe(this.testName) {
    if (testName.trim().isEmpty) throw ArgumentError.value(testName);
  }

  final String testName;
  final _timers = <Timer>{};
  final _streams = <Object, Future<void> Function()>{};
  bool _closed = false;

  void _check() {
    if (_closed) throw StateError('Test already finished');
  }

  Timer delay(Duration duration, void Function() callback) {
    _check();
    late Timer timer;
    timer = Timer(duration, () {
      _timers.remove(timer);
      callback();
    });
    _timers.add(timer);
    return timer;
  }

  Timer repeat(Duration interval, void Function(Timer) callback) {
    _check();
    final timer = Timer.periodic(interval, callback);
    _timers.add(timer);
    return timer;
  }

  Future<void> Function() listen<T>(Stream<T> source, void Function(T) onData) {
    _check();
    final key = Object();
    final subscription = source.listen(onData, onDone: () {
      _streams.remove(key);
    });
    _streams[key] = subscription.cancel;
    return () async {
      final cancel = _streams.remove(key);
      if (cancel != null) await cancel();
    };
  }

  List<Object> report() => [
    testName,
    _timers.where((timer) => timer.isActive).length,
    _streams.length,
  ];

  Future<List<Object>> finish() async {
    _check();
    _closed = true;
    final snapshot = report();
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    final cancels = _streams.values.toList();
    _streams.clear();
    await Future.wait(cancels.map((cancel) => Future.sync(cancel)));
    return snapshot;
  }
}
