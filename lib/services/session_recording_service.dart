import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/history_models.dart';
import 'gps_fix_filter.dart';

typedef LocationStreamProfile = ({
  bool highAccuracy,
  bool recording,
  bool paused,
});

LocationStreamProfile locationStreamProfile({
  required bool recording,
  required bool highAccuracyWhenIdle,
  bool paused = false,
}) => (
  highAccuracy: recording || highAccuracyWhenIdle,
  recording: recording,
  paused: recording && paused,
);

/// How often the receiver may report. The distance filter lets Android stay
/// quiet while the skier stands still.
({Duration interval, int distanceFilter}) locationSampling(
  LocationStreamProfile profile,
) {
  if (profile.paused) {
    return (interval: const Duration(seconds: 10), distanceFilter: 10);
  }
  if (profile.recording) {
    return (interval: const Duration(seconds: 1), distanceFilter: 3);
  }
  return profile.highAccuracy
      ? (interval: const Duration(seconds: 1), distanceFilter: 4)
      : (interval: const Duration(seconds: 20), distanceFilter: 25);
}

Duration locationRetryDelay(int failures) => Duration(
  seconds: switch (failures) {
    0 => 5,
    1 => 10,
    2 => 20,
    3 => 40,
    _ => 60,
  },
);

bool isNewTopSpeedRecord({
  required double sessionMaxSpeedKmh,
  required double previousPersonalRecordSpeedKmh,
}) =>
    sessionMaxSpeedKmh.isFinite &&
    previousPersonalRecordSpeedKmh.isFinite &&
    sessionMaxSpeedKmh > 50.0 &&
    sessionMaxSpeedKmh > previousPersonalRecordSpeedKmh;

double previousMaxSpeedForSession({
  required double loadedRecordSpeedKmh,
  required DateTime completedAt,
  required Iterable<({DateTime completedAt, double maxSpeedKmh})> sessions,
}) {
  var previousSpeedKmh = loadedRecordSpeedKmh;
  for (final session in sessions) {
    if (session.completedAt.isBefore(completedAt) &&
        session.maxSpeedKmh > previousSpeedKmh) {
      previousSpeedKmh = session.maxSpeedKmh;
    }
  }
  return previousSpeedKmh;
}

class SessionRecordingService {
  final List<HistoryPoint> _points = [];
  DateTime? _startedAt;
  DateTime? _activeSince;
  bool _isPaused = false;
  bool _resumeAnchorPending = false;

  bool get isPaused => _isPaused;
  bool get needsResumeAnchor => _resumeAnchorPending;
  HistoryPoint? get lastPoint => _points.isEmpty ? null : _points.last;

  bool acceptsSample(DateTime timestamp) =>
      !_isPaused && _activeSince != null && !timestamp.isBefore(_activeSince!);

  void start(DateTime startedAt) {
    _points.clear();
    _startedAt = startedAt;
    _activeSince = startedAt;
    _isPaused = false;
    _resumeAnchorPending = false;
  }

  void restorePaused(DateTime startedAt, List<HistoryPoint> points) {
    start(startedAt);
    _points.addAll(points);
    _isPaused = true;
  }

  void pause() {
    _isPaused = true;
  }

  void resume(DateTime resumedAt) {
    _activeSince = resumedAt;
    _isPaused = false;
    _resumeAnchorPending = true;
  }

  void stop() {
    _activeSince = null;
    _isPaused = false;
    _resumeAnchorPending = false;
  }

  HistoryPoint? record({
    required bool isRecording,
    required Position position,
    required double? altitudeM,
    required double speedKmh,
    bool startsNewSegment = false,
    LatLng? anchor,
  }) {
    final startedAt = _startedAt;
    if (!isRecording ||
        startedAt == null ||
        !acceptsSample(position.timestamp) ||
        position.timestamp.isBefore(startedAt) ||
        !position.latitude.isFinite ||
        position.latitude < -90 ||
        position.latitude > 90 ||
        !position.longitude.isFinite ||
        position.longitude < -180 ||
        position.longitude > 180 ||
        !position.accuracy.isFinite ||
        position.accuracy < 0 ||
        position.accuracy > gpsMaximumAccuracyMeters ||
        !speedKmh.isFinite ||
        speedKmh < 0 ||
        speedKmh > gpsMaximumSpeedKmh ||
        (_points.isNotEmpty &&
            !position.timestamp.isAfter(_points.last.time))) {
      return null;
    }
    final point = HistoryPoint(
      position: anchor ?? LatLng(position.latitude, position.longitude),
      time: position.timestamp,
      altitude: altitudeM,
      speed: speedKmh,
      startsNewSegment: _resumeAnchorPending || startsNewSegment,
    );
    _points.add(point);
    _resumeAnchorPending = false;
    return point;
  }

  List<HistoryPoint> snapshot() => List<HistoryPoint>.unmodifiable(_points);
}
