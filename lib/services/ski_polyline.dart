import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

Map<String, List<String>> encodeSkiRoutePolylines(
  List<List<LatLng>> segments,
) => {
  'trackPolylines': segments.map(encodeSkiPolyline).toList(),
  'simplifiedTrackPolylines': segments
      .map((segment) => encodeSkiPolyline(simplifySkiPolyline(segment)))
      .toList(),
};

List<List<LatLng>> decodeSkiRoutePolylines(Object? value) {
  if (value == null) return const [];
  if (value is! List || value.any((element) => element is! String)) {
    throw const FormatException('Invalid encoded route');
  }
  return value.cast<String>().map(decodeSkiPolyline).toList();
}

String encodeSkiPolyline(List<LatLng> points) {
  final result = StringBuffer();
  var lastLatitude = 0;
  var lastLongitude = 0;
  for (final point in points) {
    _checkPoint(point);
    final latitude = (point.latitude * 1e5).round();
    final longitude = (point.longitude * 1e5).round();
    for (final delta in [latitude - lastLatitude, longitude - lastLongitude]) {
      var value = delta < 0 ? ~(delta << 1) : delta << 1;
      while (value >= 0x20) {
        result.writeCharCode((0x20 | (value & 0x1f)) + 63);
        value >>= 5;
      }
      result.writeCharCode(value + 63);
    }
    lastLatitude = latitude;
    lastLongitude = longitude;
  }
  return result.toString();
}

List<LatLng> decodeSkiPolyline(String encoded) {
  var index = 0;
  var latitude = 0;
  var longitude = 0;
  int readDelta() {
    var value = 0;
    var shift = 0;
    while (true) {
      if (index >= encoded.length || shift > 30) {
        throw const FormatException('Invalid encoded polyline');
      }
      final chunk = encoded.codeUnitAt(index++) - 63;
      if (chunk < 0 || chunk > 63) {
        throw const FormatException('Invalid encoded polyline');
      }
      value |= (chunk & 0x1f) << shift;
      if (chunk < 0x20) break;
      shift += 5;
    }
    return (value & 1) == 1 ? ~(value >> 1) : value >> 1;
  }

  final points = <LatLng>[];
  while (index < encoded.length) {
    latitude += readDelta();
    longitude += readDelta();
    final point = LatLng(latitude / 1e5, longitude / 1e5);
    _checkPoint(point);
    points.add(point);
  }
  return points;
}

List<LatLng> simplifySkiPolyline(
  List<LatLng> points, {
  double toleranceMeters = 5,
}) {
  if (!toleranceMeters.isFinite || toleranceMeters < 0) {
    throw ArgumentError.value(toleranceMeters, 'toleranceMeters');
  }
  for (final point in points) {
    _checkPoint(point);
  }
  if (points.length <= 2 || toleranceMeters == 0) return List.of(points);

  final origin = points.first;
  final longitudeScale =
      111319.49 * math.cos(origin.latitude * math.pi / 180);
  final projected = points.map((point) {
    final longitudeDelta =
        ((point.longitude - origin.longitude + 540) % 360) - 180;
    return (
      x: longitudeDelta * longitudeScale,
      y: (point.latitude - origin.latitude) * 111319.49,
    );
  }).toList();
  final keep = List<bool>.filled(points.length, false)
    ..first = true
    ..last = true;
  final ranges = <(int, int)>[(0, points.length - 1)];
  final toleranceSquared = toleranceMeters * toleranceMeters;
  while (ranges.isNotEmpty) {
    final (first, last) = ranges.removeLast();
    final start = projected[first];
    final end = projected[last];
    final dx = end.x - start.x;
    final dy = end.y - start.y;
    final lengthSquared = dx * dx + dy * dy;
    var maxDistanceSquared = toleranceSquared;
    var farthest = -1;
    for (var i = first + 1; i < last; i++) {
      final point = projected[i];
      final t = lengthSquared == 0
          ? 0.0
          : (((point.x - start.x) * dx + (point.y - start.y) * dy) /
                    lengthSquared)
                .clamp(0.0, 1.0);
      final distanceX = point.x - (start.x + t * dx);
      final distanceY = point.y - (start.y + t * dy);
      final distanceSquared = distanceX * distanceX + distanceY * distanceY;
      if (distanceSquared > maxDistanceSquared) {
        maxDistanceSquared = distanceSquared;
        farthest = i;
      }
    }
    if (farthest >= 0) {
      keep[farthest] = true;
      ranges.add((first, farthest));
      ranges.add((farthest, last));
    }
  }
  return [for (var i = 0; i < points.length; i++) if (keep[i]) points[i]];
}

void _checkPoint(LatLng point) {
  if (!point.latitude.isFinite ||
      point.latitude.abs() > 90 ||
      !point.longitude.isFinite ||
      point.longitude.abs() > 180) {
    throw const FormatException('Invalid polyline coordinate');
  }
}
