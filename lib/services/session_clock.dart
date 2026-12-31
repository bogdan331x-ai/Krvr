/// A [Stopwatch] on wall-clock time. Android's monotonic clock stands still
/// while the processor sleeps, which would shorten a pocketed session.
class SessionClock {
  SessionClock({this.now = DateTime.now});

  final DateTime Function() now;
  Duration _accumulated = Duration.zero;
  DateTime? _startedAt;

  Duration get elapsed {
    final startedAt = _startedAt;
    if (startedAt == null) return _accumulated;
    final running = now().difference(startedAt);
    return running.isNegative ? _accumulated : _accumulated + running;
  }

  void start() => _startedAt ??= now();

  void stop() {
    _accumulated = elapsed;
    _startedAt = null;
  }

  void reset() {
    _accumulated = Duration.zero;
    if (_startedAt != null) _startedAt = now();
  }
}
