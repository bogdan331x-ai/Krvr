import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../services/weather_service.dart';

class HistoryPoint {
  const HistoryPoint({
    required this.position,
    required this.time,
    this.altitude,
    this.speed,
  });

  final LatLng position;
  final DateTime time;
  final double? altitude;
  final double? speed;

  Map<String, Object?> toJson() => {
    'lat': position.latitude,
    'lng': position.longitude,
    'time': time.toUtc().toIso8601String(),
    if (altitude != null) 'altitude': altitude,
    if (speed != null) 'speed': speed,
  };

  static HistoryPoint? fromJson(Object? value) {
    if (value is! Map) return null;
    final lat = value['lat'];
    final lng = value['lng'];
    final time = value['time'];
    if (lat is! num || lng is! num || time is! String) return null;
    final latitude = lat.toDouble();
    final longitude = lng.toDouble();
    final parsedTime = DateTime.tryParse(time);
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180 ||
        parsedTime == null) {
      return null;
    }
    double? finite(Object? input) {
      if (input is! num) return null;
      final result = input.toDouble();
      return result.isFinite ? result : null;
    }

    return HistoryPoint(
      position: LatLng(latitude, longitude),
      time: parsedTime,
      altitude: finite(value['altitude']),
      speed: finite(value['speed']),
    );
  }
}

class HistorySession {
  const HistorySession({
    required this.id,
    required this.name,
    required this.dateLabel,
    required this.durationLabel,
    required this.distanceKm,
    required this.downhillDistanceKm,
    required this.verticalDropM,
    required this.averageSpeedKmh,
    required this.maxSpeedKmh,
    required this.route,
    required this.samples,
    required this.onDetails,
    this.runs,
    this.downhillSeconds,
    this.movingSeconds,
    this.weather,
  });

  final String id;
  final String name;
  final String dateLabel;
  final String durationLabel;
  final double? distanceKm;
  final double downhillDistanceKm;
  final int verticalDropM;
  final double averageSpeedKmh;
  final double maxSpeedKmh;
  final List<LatLng> route;
  final List<HistoryPoint> samples;
  final VoidCallback onDetails;
  final int? runs;
  final int? downhillSeconds;
  final int? movingSeconds;
  final WeatherSnapshot? weather;
}
