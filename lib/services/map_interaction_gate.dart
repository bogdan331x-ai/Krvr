import 'dart:async';

class MapInteractionGate {
  MapInteractionGate({
    required this.onSettled,
    this.quietPeriod = const Duration(milliseconds: 350),
    this.nowMicros,
  });

  final void Function() onSettled;
  final Duration quietPeriod;
  final int Function()? nowMicros;
  final Stopwatch _clock = Stopwatch()..start();
  int get _now => nowMicros?.call() ?? _clock.elapsedMicroseconds;
  final Set<String> _gestures = {};
  Timer? _timer;
  Completer<void>? _idleWaiter;
  int _lastMotionMicros = 0;
  bool _settling = false;
  bool _disposed = false;

  bool get busy => _settling || _gestures.isNotEmpty;
  bool isActive(String gesture) => _gestures.contains(gesture);

  Future<void> waitUntilIdle() =>
      busy ? (_idleWaiter ??= Completer<void>()).future : Future<void>.value();

  bool begin(String gesture) {
    if (_disposed) return false;
    final wasBusy = busy;
    _settling = true;
    _gestures.add(gesture);
    _timer?.cancel();
    _timer = null;
    return !wasBusy;
  }

  void moved() {
    if (busy) _lastMotionMicros = _now;
  }

  void end(String gesture) {
    if (_disposed || !_gestures.remove(gesture) || _gestures.isNotEmpty) {
      return;
    }
    _lastMotionMicros = _now;
    _waitForQuiet();
  }

  void _waitForQuiet() {
    _timer?.cancel();
    final remaining = quietPeriod.inMicroseconds - (_now - _lastMotionMicros);
    _timer = Timer(Duration(microseconds: remaining > 0 ? remaining : 0), () {
      _timer = null;
      if (_disposed || _gestures.isNotEmpty) return;
      if (_now - _lastMotionMicros < quietPeriod.inMicroseconds) {
        _waitForQuiet();
      } else {
        _settling = false;
        _completeIdleWaiter();
        onSettled();
      }
    });
  }

  void reset() {
    _timer?.cancel();
    _timer = null;
    _gestures.clear();
    _settling = false;
    _completeIdleWaiter();
  }

  void _completeIdleWaiter() {
    final waiter = _idleWaiter;
    _idleWaiter = null;
    waiter?.complete();
  }

  void dispose() {
    _disposed = true;
    reset();
  }
}
