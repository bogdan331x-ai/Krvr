import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/history_models.dart';

const gpsMaximumAccuracyMeters = 25.0;
const gpsMaximumSpeedKmh = 150.0;

class GpsFixAssessment {
  const GpsFixAssessment({
    required this.accepted,
    required this.isStationary,
    required this.startsNewSegment,
    required this.movementMeters,
    required this.speedKmh,
  });

  final bool accepted;
  final bool isStationary;
  final bool startsNewSegment;
  final double movementMeters;
  final double speedKmh;
}

GpsFixAssessment assessGpsFix({
  required LatLng point,
  required DateTime timestamp,
  required double accuracyMeters,
  required LatLng? previousPoint,
  required DateTime? previousTimestamp,
  required DateTime? previousFixTimestamp,
  required double? previousAnchorAccuracyMeters,
}) {
  const rejected = GpsFixAssessment(
    accepted: false,
    isStationary: false,
    startsNewSegment: false,
    movementMeters: 0,
    speedKmh: 0,
  );
  if (!_validPoint(point) ||
      !accuracyMeters.isFinite ||
      accuracyMeters < 0 ||
      accuracyMeters > gpsMaximumAccuracyMeters) {
    return rejected;
  }
  if (previousPoint == null || previousTimestamp == null) {
    return const GpsFixAssessment(
      accepted: true,
      isStationary: false,
      startsNewSegment: false,
      movementMeters: 0,
      speedKmh: 0,
    );
  }

  final elapsedSinceFix = previousFixTimestamp == null
      ? timestamp.difference(previousTimestamp)
      : timestamp.difference(previousFixTimestamp);
  if (elapsedSinceFix <= Duration.zero) return rejected;
  if (elapsedSinceFix > historyTrackSegmentGap) {
    return const GpsFixAssessment(
      accepted: true,
      isStationary: false,
      startsNewSegment: true,
      movementMeters: 0,
      speedKmh: 0,
    );
  }

  final elapsedFromAnchor = timestamp.difference(previousTimestamp);
  if (elapsedFromAnchor <= Duration.zero) return rejected;
  final movementMeters = const Distance().as(
    LengthUnit.Meter,
    previousPoint,
    point,
  );
  final anchorAccuracy =
      previousAnchorAccuracyMeters != null &&
          previousAnchorAccuracyMeters.isFinite &&
          previousAnchorAccuracyMeters > 0
      ? previousAnchorAccuracyMeters
      : 5.0;
  final currentAccuracy = accuracyMeters > 0 ? accuracyMeters : 5.0;
  final minimumMovementMeters = math.max(
    4.5,
    math.max(anchorAccuracy, currentAccuracy),
  );
  if (movementMeters < minimumMovementMeters) {
    return const GpsFixAssessment(
      accepted: true,
      isStationary: true,
      startsNewSegment: false,
      movementMeters: 0,
      speedKmh: 0,
    );
  }

  final speedKmh = movementMeters / elapsedFromAnchor.inMilliseconds * 3600;
  if (!speedKmh.isFinite || speedKmh > gpsMaximumSpeedKmh) return rejected;
  return GpsFixAssessment(
    accepted: true,
    isStationary: false,
    startsNewSegment: false,
    movementMeters: movementMeters,
    speedKmh: speedKmh,
  );
}

bool _validPoint(LatLng point) =>
    point.latitude.isFinite &&
    point.latitude >= -90 &&
    point.latitude <= 90 &&
    point.longitude.isFinite &&
    point.longitude >= -180 &&
    point.longitude <= 180;
