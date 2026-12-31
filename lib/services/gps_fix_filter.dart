import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/history_models.dart';

const gpsMaximumAccuracyMeters = 25.0;
const gpsMaximumSpeedKmh = 220.0;
// About 6 m/s², more than a skier or a car gains between two fixes.
const _maximumAccelerationKmhPerSecond = 22.0;
const _speedNoiseKmh = 18.0;
const _maximumSpeedAccuracyMps = 3.0;
const _stationarySpeedMps = 0.7;
const _maximumSustainedInterval = Duration(seconds: 5);

/// The speed both of two consecutive samples support, so that a single spike
/// never becomes a session's top speed.
double sustainedSpeedKmh(HistoryPoint? previous, HistoryPoint current) {
  if (previous == null || current.startsNewSegment) return 0;
  final elapsed = current.time.difference(previous.time);
  if (elapsed <= Duration.zero || elapsed > _maximumSustainedInterval) return 0;
  return math.min(previous.speed ?? 0, current.speed ?? 0);
}

double confirmedMaxSpeedKmh(List<HistoryPoint> points) {
  var maximum = 0.0;
  for (var i = 1; i < points.length; i++) {
    maximum = math.max(maximum, sustainedSpeedKmh(points[i - 1], points[i]));
  }
  return maximum;
}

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
  double dopplerSpeedMps = 0,
  double speedAccuracyMps = 0,
  double? previousSpeedKmh,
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
  final elapsedFromAnchor = timestamp.difference(previousTimestamp);
  if (elapsedFromAnchor <= Duration.zero) return rejected;
  final movementMeters = const Distance().as(
    LengthUnit.Meter,
    previousPoint,
    point,
  );
  final derivedKmh = movementMeters / elapsedFromAnchor.inMilliseconds * 3600;
  if (!derivedKmh.isFinite || derivedKmh > gpsMaximumSpeedKmh) return rejected;
  // The receiver's Doppler speed is far steadier than position differences,
  // but is only trusted when the receiver also reports its accuracy.
  final dopplerMps =
      speedAccuracyMps > 0 &&
          speedAccuracyMps <= _maximumSpeedAccuracyMps &&
          dopplerSpeedMps >= 0 &&
          dopplerSpeedMps * 3.6 <= gpsMaximumSpeedKmh
      ? dopplerSpeedMps
      : null;
  if (elapsedSinceFix > historyTrackSegmentGap &&
      movementMeters > historyStationaryGapMeters) {
    return GpsFixAssessment(
      accepted: true,
      isStationary: false,
      startsNewSegment: true,
      movementMeters: 0,
      speedKmh: (dopplerMps ?? 0) * 3.6,
    );
  }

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
  final resting =
      dopplerMps != null &&
      dopplerMps < _stationarySpeedMps &&
      movementMeters < minimumMovementMeters * 2;
  if (movementMeters < minimumMovementMeters || resting) {
    return const GpsFixAssessment(
      accepted: true,
      isStationary: true,
      startsNewSegment: false,
      movementMeters: 0,
      speedKmh: 0,
    );
  }

  final seconds = elapsedSinceFix.inMilliseconds / 1000;
  if (dopplerMps != null &&
      derivedKmh > dopplerMps * 3.6 + _speedNoiseKmh &&
      movementMeters - dopplerMps * seconds >
          anchorAccuracy + currentAccuracy + 5) {
    return rejected;
  }
  final speedKmh = dopplerMps == null ? derivedKmh : dopplerMps * 3.6;
  // The allowance grows with time, so a real change is accepted shortly after.
  if (previousSpeedKmh != null &&
      speedKmh >
          previousSpeedKmh +
              _maximumAccelerationKmhPerSecond * seconds +
              _speedNoiseKmh &&
      (dopplerMps == null || derivedKmh < speedKmh - _speedNoiseKmh)) {
    return rejected;
  }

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
