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
    var descending = false;
    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final point = points[i];
      final seconds = point.time.difference(previous.time).inSeconds;
      if (point.startsNewSegment ||
          seconds <= 0 ||
          seconds > historyTrackSegmentGap.inSeconds) {
        descending = false;
        continue;
      }
      final speed = point.speed;
      if (speed != null) {
        hasSpeed = true;
        if (speed > 2) movingSeconds += seconds;
      }
      if (previous.altitude == null ||
          point.altitude == null ||
          speed == null) {
        descending = false;
        continue;
      }
      hasElevation = true;
      final change = point.altitude! - previous.altitude!;
      if (change <= -3 && speed > 2) {
        if (!descending) runs++;
        descending = true;
        downhillSeconds += seconds;
      } else if (change >= 3 || speed <= 2) {
        descending = false;
      }
    }
    return SessionEstimates(
      runs: hasElevation ? runs : null,
      downhillSeconds: hasElevation ? downhillSeconds : null,
      movingSeconds: hasSpeed ? movingSeconds : null,
    );
  }
}
