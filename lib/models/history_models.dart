import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../services/weather_service.dart';

const historyTrackSegmentGap = Duration(seconds: 20);
const historyStationaryGapMeters = 30.0;

/// Location is filtered by distance while recording, so standing still is
/// silent. A long silence only breaks the track if the position also jumped.
bool isHistoryTrackGap(HistoryPoint previous, HistoryPoint current) {
  final elapsed = current.time.difference(previous.time);
  return current.startsNewSegment ||
      elapsed <= Duration.zero ||
      (elapsed > historyTrackSegmentGap &&
          const Distance().as(
                LengthUnit.Meter,
                previous.position,
                current.position,
              ) >
              historyStationaryGapMeters);
}

List<List<HistoryPoint>> splitHistoryTrack(List<HistoryPoint> points) {
  final segments = <List<HistoryPoint>>[];
  for (final point in points) {
    if (segments.isEmpty || isHistoryTrackGap(segments.last.last, point)) {
      segments.add([point]);
    } else {
      segments.last.add(point);
    }
  }
  return segments;
}

List<List<LatLng>> historyRouteSegments(List<HistoryPoint> points) =>
    splitHistoryTrack(points)
        .map((segment) => segment.map((point) => point.position).toList())
        .toList();

class HistoryPoint {
  const HistoryPoint({
    required this.position,
    required this.time,
    this.altitude,
    this.speed,
    this.startsNewSegment = false,
  });

  final LatLng position;
  final DateTime time;
  final double? altitude;
  final double? speed;
  final bool startsNewSegment;

  Map<String, Object?> toJson() => {
    'lat': position.latitude,
    'lng': position.longitude,
    'time': time.toUtc().toIso8601String(),
    if (altitude != null) 'altitude': altitude,
    if (speed != null) 'speed': speed,
    if (startsNewSegment) 'startsNewSegment': true,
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
      startsNewSegment: value['startsNewSegment'] == true,
    );
  }
}

enum SkiActivityType { ascent, downhill }

class SkiActivitySegment {
  const SkiActivitySegment({
    required this.type,
    required this.startedAt,
    required this.endedAt,
    required this.distanceKm,
    required this.verticalMeters,
    required this.averageSpeedKmh,
    required this.maxSpeedKmh,
    this.pisteRef,
    this.pisteName,
    this.liftName,
  });

  final SkiActivityType type;
  final DateTime startedAt;
  final DateTime endedAt;
  final double distanceKm;
  final int verticalMeters;
  final double averageSpeedKmh;
  final double maxSpeedKmh;
  final String? pisteRef;
  final String? pisteName;
  final String? liftName;

  Map<String, Object?> toJson() => {
    'type': type.name,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'endedAt': endedAt.toUtc().toIso8601String(),
    'distanceKm': distanceKm,
    'verticalMeters': verticalMeters,
    'averageSpeedKmh': averageSpeedKmh,
    'maxSpeedKmh': maxSpeedKmh,
    if (pisteRef != null) 'pisteRef': pisteRef,
    if (pisteName != null) 'pisteName': pisteName,
    if (liftName != null) 'liftName': liftName,
  };

  static SkiActivitySegment? fromJson(Object? value) {
    if (value is! Map ||
        value['type'] is! String ||
        value['startedAt'] is! String ||
        value['endedAt'] is! String) {
      return null;
    }
    SkiActivityType? type;
    for (final entry in SkiActivityType.values) {
      if (entry.name == value['type']) {
        type = entry;
        break;
      }
    }
    final startedAt = DateTime.tryParse(value['startedAt'] as String);
    final endedAt = DateTime.tryParse(value['endedAt'] as String);
    if (type == null || startedAt == null || endedAt == null) return null;
    double number(String key) {
      final item = value[key];
      return item is num && item.toDouble().isFinite ? item.toDouble() : 0;
    }

    return SkiActivitySegment(
      type: type,
      startedAt: startedAt,
      endedAt: endedAt,
      distanceKm: number('distanceKm'),
      verticalMeters: number('verticalMeters').round(),
      averageSpeedKmh: number('averageSpeedKmh'),
      maxSpeedKmh: number('maxSpeedKmh'),
      pisteRef: value['pisteRef'] is String
          ? value['pisteRef'] as String
          : null,
      pisteName: value['pisteName'] is String
          ? value['pisteName'] as String
          : null,
      liftName: value['liftName'] is String
          ? value['liftName'] as String
          : null,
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
    this.elapsedSeconds,
    this.weather,
    this.onDelete,
    this.simplifiedRouteSegments = const [],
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
  final List<List<LatLng>> simplifiedRouteSegments;
  final VoidCallback onDetails;
  final int? runs;
  final int? downhillSeconds;
  final int? movingSeconds;
  final int? elapsedSeconds;
  final WeatherSnapshot? weather;
  final VoidCallback? onDelete;
}
