class LocationWatchPolicy {
  static const idleInterval = Duration(minutes: 10);
  static const liveInterval = Duration(seconds: 15);
  static const watchDuration = Duration(minutes: 5);
  static const requestCooldown = Duration(seconds: 2);

  DateTime? lastPublishedAt;
  final Map<String, DateTime> _watches = {};

  void updateWatches(Map<String, DateTime> watches) {
    _watches
      ..clear()
      ..addAll(watches);
  }

  bool isWatchedAt(DateTime now) =>
      _watches.values.any((expiresAt) => expiresAt.isAfter(now));

  bool isDueAt(DateTime now) {
    final last = lastPublishedAt;
    return last == null ||
        now.difference(last) >=
            (isWatchedAt(now) ? liveInterval : idleInterval);
  }
}

class WatchRequestThrottle {
  DateTime? lastSentAt;

  Duration delayAt(DateTime now) {
    const debounce = Duration(seconds: 1);
    final last = lastSentAt;
    if (last == null) return debounce;
    final remaining =
        LocationWatchPolicy.requestCooldown - now.difference(last);
    return remaining > debounce ? remaining : debounce;
  }
}
