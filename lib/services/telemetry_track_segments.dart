import 'package:latlong2/latlong.dart';

import '../models/history_models.dart';

class TelemetryTrackSegments {
  static const _verticalThresholdM = 3.0;

  final List<List<LatLng>> segments = [];
  HistoryPoint? _previous;
  double? _extremeAltitude;
  int _direction = 0;

  void clear() {
    segments.clear();
    _previous = null;
    _extremeAltitude = null;
    _direction = 0;
  }

  void add(HistoryPoint point) {
    final previous = _previous;
    final elapsed = previous == null
        ? null
        : point.time.difference(previous.time);
    if (previous == null ||
        point.startsNewSegment ||
        elapsed! <= Duration.zero ||
        elapsed > historyTrackSegmentGap) {
      segments.add([point.position]);
      _direction = 0;
      _extremeAltitude = point.altitude;
      _previous = point;
      return;
    }

    final altitude = point.altitude;
    if (altitude != null && altitude.isFinite) {
      final extreme = _extremeAltitude;
      if (extreme == null) {
        _extremeAltitude = altitude;
      } else if (_direction == 0) {
        final change = altitude - extreme;
        if (change.abs() >= _verticalThresholdM) {
          _direction = change > 0 ? 1 : -1;
          _extremeAltitude = altitude;
        }
      } else if ((_direction < 0 &&
              altitude >= extreme + _verticalThresholdM) ||
          (_direction > 0 && altitude <= extreme - _verticalThresholdM)) {
        segments.add([previous.position]);
        _direction = -_direction;
        _extremeAltitude = altitude;
      } else if ((_direction < 0 && altitude < extreme) ||
          (_direction > 0 && altitude > extreme)) {
        _extremeAltitude = altitude;
      }
    }
    segments.last.add(point.position);
    _previous = point;
  }
}
