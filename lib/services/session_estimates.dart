import 'dart:math' as math;

import '../models/history_models.dart';

class SessionEstimates {
  const SessionEstimates({
    required this.runs,
    required this.downhillSeconds,
    required this.movingSeconds,
  });

  final int? runs;
  final int? downhillSeconds;
  final int? movingSeconds;

  factory SessionEstimates.fromPoints(List<HistoryPoint> points) {
    var runs = 0;
    var downhillSeconds = 0;
    var movingSeconds = 0;
    var hasElevation = false;
    var hasSpeed = false;
    // A run is a real drop from a high point, however finely it is sampled;
    // standing still on the slope does not split it.
    const runDropM = 15.0;
    const elevationNoiseM = 3.0;
    var inRun = false;
    double? peak;
    double? trough;
    double? reference;
    var pendingSeconds = 0;
    void reset() {
      inRun = false;
      peak = trough = reference = null;
      pendingSeconds = 0;
    }

    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final point = points[i];
      final seconds = point.time.difference(previous.time).inSeconds;
      if (isHistoryTrackGap(previous, point)) {
        reset();
        continue;
      }
      // A silent stop is neither moving nor downhill time.
      final activeSeconds = seconds > historyTrackSegmentGap.inSeconds
          ? 0
          : seconds;
      final speed = point.speed;
      if (speed != null) {
        hasSpeed = true;
        if (speed > 2) movingSeconds += activeSeconds;
      }
      final altitude = point.altitude;
      if (previous.altitude == null || altitude == null || speed == null) {
        reset();
        continue;
      }
      hasElevation = true;

      final from = reference ??= previous.altitude!;
      pendingSeconds += activeSeconds;
      if (speed <= 2 || (altitude - from).abs() >= elevationNoiseM) {
        if (speed > 2 && altitude < from) downhillSeconds += pendingSeconds;
        reference = altitude;
        pendingSeconds = 0;
      }

      if (inRun) {
        trough = math.min(trough!, altitude);
        if (altitude - trough! >= runDropM) {
          inRun = false;
          peak = altitude;
        }
      } else {
        peak = math.max(peak ?? previous.altitude!, altitude);
        if (peak! - altitude >= runDropM && speed > 2) {
          runs++;
          inRun = true;
          trough = altitude;
        }
      }
    }
    return SessionEstimates(
      runs: hasElevation ? runs : null,
      downhillSeconds: hasElevation ? downhillSeconds : null,
      movingSeconds: hasSpeed ? movingSeconds : null,
    );
  }
}
