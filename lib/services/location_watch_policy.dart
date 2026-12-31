import 'package:latlong2/latlong.dart';

class LocationWatchPolicy {
  static const minimumChangeMeters = 10;
  // Friends treat a position older than 30 seconds as offline.
  static const keepAliveInterval = Duration(seconds: 20);
  static const idleInterval = Duration(minutes: 10);
  static const liveInterval = Duration(seconds: 15);
  static const watchDuration = Duration(minutes: 5);
  static const requestCooldown = Duration(seconds: 2);

  DateTime? lastPublishedAt;
  LatLng? lastPublishedPoint;
  final Map<String, DateTime> _watches = {};

  /// Whether an upload would tell anyone something new, or keep it fresh.
  bool isWorthPublishing(LatLng point, DateTime now) {
    final last = lastPublishedAt;
    final lastPoint = lastPublishedPoint;
    return last == null ||
        lastPoint == null ||
        const Distance().as(LengthUnit.Meter, lastPoint, point) >=
            minimumChangeMeters ||
        now.difference(last) >=
            (isWatchedAt(now) ? keepAliveInterval : idleInterval);
  }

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
