import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/history_models.dart';
import '../ski_map_data.dart';

class SkiActivityAnalyzer {
  const SkiActivityAnalyzer();

  List<SkiActivitySegment> analyze(
    List<HistoryPoint> points,
    List<SkiMapFeature> features,
  ) {
    final results = <SkiActivitySegment>[];
    _ActivityBuilder? active;

    void finishActive() {
      final builder = active;
      if (builder == null) return;
      results.add(builder.build());
      active = null;
    }

    for (var index = 1; index < points.length; index++) {
      final previous = points[index - 1];
      final point = points[index];
      final elapsed = point.time.difference(previous.time);
      if (point.startsNewSegment ||
          elapsed <= Duration.zero ||
          elapsed > historyTrackSegmentGap) {
        finishActive();
        continue;
      }

      final distanceMeters = const Distance().as(
        LengthUnit.Meter,
        previous.position,
        point.position,
      );
      if (distanceMeters < 2) continue;

      final altitudeChange = previous.altitude == null || point.altitude == null
          ? null
          : point.altitude! - previous.altitude!;
      final SkiActivityType? nextType;
      if (altitudeChange != null && altitudeChange <= -3) {
        nextType = SkiActivityType.downhill;
      } else if (altitudeChange != null && altitudeChange >= 3) {
        nextType = SkiActivityType.ascent;
      } else {
        nextType = active?.type;
      }
      if (nextType == null) continue;
      if (active != null && active!.type != nextType) finishActive();
      active ??= _ActivityBuilder(type: nextType, startedAt: previous.time);

      final speedKmh =
          point.speed ?? (distanceMeters / elapsed.inMilliseconds * 3600);
      final closestFeature = _closestFeature(
        point.position,
        features,
        isLift: nextType == SkiActivityType.ascent,
      );
      active!.add(
        endedAt: point.time,
        distanceMeters: distanceMeters,
        altitudeChange: altitudeChange ?? 0,
        speedKmh: speedKmh,
        piste: nextType == SkiActivityType.downhill ? closestFeature : null,
        lift: nextType == SkiActivityType.ascent ? closestFeature : null,
      );
    }
    finishActive();
    return List<SkiActivitySegment>.unmodifiable(results);
  }
}

class _ActivityBuilder {
  _ActivityBuilder({required this.type, required this.startedAt});

  final SkiActivityType type;
  final DateTime startedAt;
  DateTime? endedAt;
  double distanceMeters = 0;
  int verticalMeters = 0;
  double speedTotal = 0;
  int speedSamples = 0;
  double maxSpeedKmh = 0;
  final Map<String, int> _pisteVotes = {};
  final Map<String, int> _liftVotes = {};

  void add({
    required DateTime endedAt,
    required double distanceMeters,
    required double altitudeChange,
    required double speedKmh,
    SkiMapFeature? piste,
    SkiMapFeature? lift,
  }) {
    this.endedAt = endedAt;
    this.distanceMeters += distanceMeters;
    final directionalVerticalChange = type == SkiActivityType.downhill
        ? math.max(0, -altitudeChange)
        : math.max(0, altitudeChange);
    verticalMeters += directionalVerticalChange.round();
    speedTotal += speedKmh;
    speedSamples++;
    maxSpeedKmh = math.max(maxSpeedKmh, speedKmh).toDouble();
    final pisteRef = piste == null ? null : _officialPisteRef(piste);
    if (pisteRef != null) {
      _pisteVotes.update(pisteRef, (count) => count + 1, ifAbsent: () => 1);
    }
    final liftName = lift == null ? null : _liftDisplayName(lift);
    if (liftName != null) {
      _liftVotes.update(liftName, (count) => count + 1, ifAbsent: () => 1);
    }
  }

  SkiActivitySegment build() {
    final pisteRef = _mostCommon(_pisteVotes);
    final endedAt = this.endedAt ?? startedAt;
    return SkiActivitySegment(
      type: type,
      startedAt: startedAt,
      endedAt: endedAt,
      distanceKm: distanceMeters / 1000,
      verticalMeters: verticalMeters,
      averageSpeedKmh: speedSamples == 0 ? 0 : speedTotal / speedSamples,
      maxSpeedKmh: maxSpeedKmh,
      pisteRef: type == SkiActivityType.downhill ? pisteRef : null,
      pisteName: pisteRef == null ? null : 'Piste $pisteRef',
      liftName: type == SkiActivityType.ascent ? _mostCommon(_liftVotes) : null,
    );
  }
}

SkiMapFeature? _closestFeature(
  LatLng point,
  List<SkiMapFeature> features, {
  required bool isLift,
}) {
  const maximumMatchDistanceMeters = 55.0;
  SkiMapFeature? closest;
  var minimumDistance = maximumMatchDistanceMeters;
  for (final feature in features) {
    if (feature.isLift != isLift) continue;
    if (!isLift && _officialPisteRef(feature) == null) continue;
    if (RegExp(r'\bmathon\b', caseSensitive: false).hasMatch(feature.sector)) {
      continue;
    }
    for (final segment in feature.segments) {
      for (var index = 1; index < segment.length; index++) {
        final distance = _pointToSegmentDistance(
          point,
          segment[index - 1],
          segment[index],
        );
        if (distance < minimumDistance) {
          minimumDistance = distance;
          closest = feature;
        }
      }
    }
  }
  return closest;
}

double _pointToSegmentDistance(LatLng point, LatLng start, LatLng end) {
  const latitudeMetersPerDegree = 111320.0;
  final latitudeRadians = point.latitude * math.pi / 180;
  final longitudeMetersPerDegree =
      latitudeMetersPerDegree * math.cos(latitudeRadians);
  final dx = (end.longitude - start.longitude) * longitudeMetersPerDegree;
  final dy = (end.latitude - start.latitude) * latitudeMetersPerDegree;
  final px = (point.longitude - start.longitude) * longitudeMetersPerDegree;
  final py = (point.latitude - start.latitude) * latitudeMetersPerDegree;
  final lengthSquared = dx * dx + dy * dy;
  final projection = lengthSquared == 0
      ? 0.0
      : ((px * dx + py * dy) / lengthSquared).clamp(0, 1).toDouble();
  final nearest = LatLng(
    start.latitude + (end.latitude - start.latitude) * projection,
    start.longitude + (end.longitude - start.longitude) * projection,
  );
  return const Distance().as(LengthUnit.Meter, point, nearest);
}

String? _officialPisteRef(SkiMapFeature feature) {
  final rawRef = feature.numberRef?.trim();
  if (rawRef == null) return null;
  final match = RegExp(
    r'^([1-9][0-9]?)([abc])?$',
    caseSensitive: false,
  ).firstMatch(rawRef);
  if (match == null || int.parse(match.group(1)!) > 81) return null;
  return '${match.group(1)}${match.group(2)?.toLowerCase() ?? ''}';
}

String? _liftDisplayName(SkiMapFeature feature) {
  final name = feature.name?.trim();
  if (name != null && name.isNotEmpty && name != feature.numberRef) return name;
  final type = switch (feature.aerialway?.toLowerCase()) {
    'gondola' => 'Gondola',
    'chair_lift' => 'Chairlift',
    'drag_lift' || 't-bar' => 'Drag lift',
    'magic_carpet' => 'Magic carpet',
    _ => 'Lift',
  };
  final ref = feature.numberRef;
  return ref == null ? type : '$type $ref';
}

String? _mostCommon(Map<String, int> counts) {
  if (counts.isEmpty) return null;
  return counts.entries.reduce((first, second) {
    return first.value >= second.value ? first : second;
  }).key;
}
