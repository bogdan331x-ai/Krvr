import 'package:latlong2/latlong.dart';

import 'resort_index.dart';
import '../ski_map_data.dart';

class ResortPerimeter {
  const ResortPerimeter(this.id, this.south, this.north, this.west, this.east);

  final String id;
  final double south;
  final double north;
  final double west;
  final double east;

  bool contains(LatLng point) =>
      point.latitude >= south &&
      point.latitude <= north &&
      point.longitude >= west &&
      point.longitude <= east;
}

// Approximate ski-area boundaries, not administrative resort boundaries.
const resortPerimeters = <ResortPerimeter>[
  ResortPerimeter(
    '78e5f98d8527df7216b08962f372659abcd4f711',
    46.89,
    47.00,
    10.91,
    11.04,
  ),
  ResortPerimeter(
    '7c2f2690d339d9df6f820e7c6e596a9b0ba3dce5',
    46.93,
    47.02,
    10.25,
    10.43,
  ),
];

class BufferedMapBounds {
  const BufferedMapBounds({
    required this.south,
    required this.north,
    required this.west,
    required this.east,
  });

  final double south;
  final double north;
  final double west;
  final double east;

  bool intersects(SkiMapFeature feature) {
    const margin = 0.02;
    for (final segment in feature.segments) {
      for (var i = 1; i < segment.length; i++) {
        final a = segment[i - 1];
        final b = segment[i];
        final minLat = a.latitude < b.latitude ? a.latitude : b.latitude;
        final maxLat = a.latitude > b.latitude ? a.latitude : b.latitude;
        final minLon = a.longitude < b.longitude ? a.longitude : b.longitude;
        final maxLon = a.longitude > b.longitude ? a.longitude : b.longitude;
        final latitudeOverlap =
            maxLat >= south - margin && minLat <= north + margin;
        final longitudeOverlap = west <= east
            ? maxLon >= west - margin && minLon <= east + margin
            : maxLon >= west - margin || minLon <= east + margin;
        if (latitudeOverlap && longitudeOverlap) return true;
      }
    }
    return false;
  }
}

class ResortMapSelection {
  Resort? _active;
  bool _manuallyMoved = false;

  Resort? get active => _active;
  bool get manuallyMoved => _manuallyMoved;

  Resort? _at(ResortIndex index, LatLng point) {
    for (final perimeter in resortPerimeters) {
      if (perimeter.contains(point)) return index.byId(perimeter.id);
    }
    return null;
  }

  void reset() {
    _active = null;
    _manuallyMoved = false;
  }

  void observeGps(ResortIndex index, LatLng point) {
    if (!_manuallyMoved) _active = _at(index, point);
  }

  void moveManually(ResortIndex index, LatLng center) {
    _manuallyMoved = true;
    final activeId = _active?.id;
    if (activeId != null &&
        resortPerimeters.any(
          (perimeter) => perimeter.id == activeId && perimeter.contains(center),
        )) {
      return;
    }
    _active = _at(index, center);
  }

  void select(ResortIndex index, Resort resort) {
    _manuallyMoved = true;
    _active = _at(index, resort.position);
  }
}
