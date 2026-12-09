import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/history_models.dart';
import 'gps_fix_filter.dart';

class SessionRecordingService {
  final List<HistoryPoint> _points = [];
  DateTime? _startedAt;

  void start(DateTime startedAt) {
    _points.clear();
    _startedAt = startedAt;
  }

  void record({
    required bool isRecording,
    required Position position,
    required double? altitudeM,
    required double speedKmh,
  }) {
    final startedAt = _startedAt;
    if (!isRecording ||
        startedAt == null ||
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
        speedKmh > gpsMaximumSpeedKmh) {
      return;
    }
    _points.add(
      HistoryPoint(
        position: LatLng(position.latitude, position.longitude),
        time: position.timestamp,
        altitude: altitudeM,
        speed: speedKmh,
      ),
    );
  }

  List<HistoryPoint> snapshot() => List<HistoryPoint>.unmodifiable(_points);
}
