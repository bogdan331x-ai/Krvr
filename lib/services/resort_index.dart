import 'dart:convert';
import 'dart:math' as math;

import 'package:diacritic/diacritic.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

// Expand sharp s first because the folding library otherwise maps it to one s.
String normalizeSearchText(String input) =>
    removeDiacritics(input.toLowerCase().replaceAll('ß', 'ss'));

class Resort {
  const Resort({
    required this.id,
    required this.name,
    required this.country,
    required this.position,
  });

  final String id;
  final String name;
  final String country;
  final LatLng position;
}

class ResortIndex {
  ResortIndex(this.resorts)
    : _byId = {for (final resort in resorts) resort.id: resort};

  final List<Resort> resorts;
  final Map<String, Resort> _byId;
  final Map<Resort, String> _searchText = {};

  static Future<ResortIndex> load() async => compute(
    ResortIndex.parse,
    await rootBundle.loadString('assets/data/resorts_index.json'),
  );

  static ResortIndex parse(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException('Invalid resort index');
    final resorts = <Resort>[];
    final ids = <String>{};
    for (final item in decoded) {
      if (item is! Map) continue;
      final id = item['id'];
      final name = item['name'];
      final country = item['country'];
      final lat = item['lat'];
      final lon = item['lon'];
      if (id is! String ||
          !RegExp(r'^[a-f0-9]{40}$').hasMatch(id) ||
          ids.contains(id) ||
          name is! String ||
          name.trim().isEmpty ||
          country is! String ||
          lat is! num ||
          lon is! num ||
          !lat.isFinite ||
          !lon.isFinite ||
          lat.abs() > 90 ||
          lon.abs() > 180) {
        continue;
      }
      ids.add(id);
      resorts.add(
        Resort(
          id: id,
          name: name,
          country: country,
          position: LatLng(lat.toDouble(), lon.toDouble()),
        ),
      );
    }
    if (resorts.isEmpty) throw const FormatException('Empty resort index');
    return ResortIndex(List.unmodifiable(resorts));
  }

  Resort? byId(String id) => _byId[id];

  List<Resort> search(String query, {int limit = 20}) {
    final words = normalizeSearchText(query).trim().split(RegExp(r'\s+'));
    if (words.first.isEmpty) return const [];
    return resorts
        .where((resort) {
          final text = _searchText.putIfAbsent(
            resort,
            () => normalizeSearchText('${resort.name} ${resort.country}'),
          );
          return words.every(text.contains);
        })
        .take(limit)
        .toList(growable: false);
  }

  List<Resort> forViewport({
    required double zoom,
    required LatLng center,
    required double south,
    required double north,
    required double west,
    required double east,
  }) {
    if (zoom < 11.5) return [];
    const distance = Distance();
    const margin = 0.04;
    final visible = resorts.where((resort) {
      final point = resort.position;
      final inLongitude = west <= east
          ? point.longitude >= west - margin && point.longitude <= east + margin
          : point.longitude >= west - margin ||
                point.longitude <= east + margin;
      final inBounds =
          point.latitude >= south - margin &&
          point.latitude <= north + margin &&
          inLongitude;
      final nearby =
          (point.latitude - center.latitude).abs() < 0.11 &&
          distance(center, point) <= 12000;
      return inBounds || nearby;
    }).toList();
    visible.sort(
      (a, b) =>
          distance(center, a.position).compareTo(distance(center, b.position)),
    );
    return visible;
  }

  // The index has no resort boundaries. Avoid assigning a distant resort.
  Resort? nearest(LatLng point, {double maxDistanceMeters = 20000}) {
    Resort? result;
    var closest = maxDistanceMeters;
    const distance = Distance();
    for (final resort in resorts) {
      final latDelta = (point.latitude - resort.position.latitude).abs();
      if (latDelta * 111000 > closest) continue;
      final lonDelta = (point.longitude - resort.position.longitude).abs();
      final wrappedLon = math.min(lonDelta, 360 - lonDelta);
      if (wrappedLon * 111000 * math.cos(point.latitude * math.pi / 180).abs() >
          closest * 1.01) {
        continue;
      }
      final meters = distance.as(LengthUnit.Meter, point, resort.position);
      if (meters <= closest) {
        closest = meters;
        result = resort;
      }
    }
    return result;
  }

  Resort? matchTrack(List<LatLng> points) {
    if (points.isEmpty) return null;
    final counts = <String, int>{};
    final step = math.max(1, (points.length / 30).ceil());
    for (var i = 0; i < points.length; i += step) {
      final resort = nearest(points[i]);
      if (resort != null) {
        counts.update(resort.id, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    if (counts.isEmpty) return null;
    final id = counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return byId(id);
  }
}
