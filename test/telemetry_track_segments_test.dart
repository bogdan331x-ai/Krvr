import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:flutter_application_ski/models/history_models.dart';
import 'package:flutter_application_ski/services/telemetry_track_segments.dart';

void main() {
  test('keeps ten descents separate across gradual ascents', () {
    final track = TelemetryTrackSegments();
    final start = DateTime.utc(2026);
    final points = <LatLng>[];
    var index = 0;
    void add(double altitude) {
      final position = LatLng(46 + index * 0.00001, 10);
      points.add(position);
      track.add(
        HistoryPoint(
          position: position,
          time: start.add(Duration(seconds: index++)),
          altitude: altitude,
        ),
      );
    }

    add(100);
    for (var run = 0; run < 10; run++) {
      add(98);
      add(96);
      add(94);
      if (run < 9) {
        add(96);
        add(98);
        add(100);
      }
    }

    expect(track.segments, hasLength(19));
    expect(track.segments.every((segment) => segment.length >= 2), isTrue);
    expect(track.segments.first.first, const LatLng(46, 10));
    expect(
      track.segments.last.last.latitude,
      closeTo(46 + (index - 1) * 0.00001, 1e-10),
    );
    for (var i = 1; i < track.segments.length; i++) {
      expect(track.segments[i].first, track.segments[i - 1].last);
    }
    expect([
      ...track.segments.first,
      for (final segment in track.segments.skip(1)) ...segment.skip(1),
    ], points);
  });

  test('small altitude fluctuations do not split a descent', () {
    final track = TelemetryTrackSegments();
    final start = DateTime.utc(2026);
    final altitudes = [100.0, 96.0, 98.0, 95.0, 97.0, 94.0];
    for (var index = 0; index < altitudes.length; index++) {
      track.add(
        HistoryPoint(
          position: LatLng(46 + index * 0.00001, 10),
          time: start.add(Duration(seconds: index)),
          altitude: altitudes[index],
        ),
      );
    }
    expect(track.segments.single, hasLength(altitudes.length));
  });

  test('honors explicit breaks, time gaps and missing altitude', () {
    final track = TelemetryTrackSegments();
    final start = DateTime.utc(2026);
    HistoryPoint point(int seconds, {bool newSegment = false}) => HistoryPoint(
      position: LatLng(46 + seconds * 0.00001, 10),
      time: start.add(Duration(seconds: seconds)),
      startsNewSegment: newSegment,
    );

    for (final sample in [
      point(0),
      point(1),
      point(2, newSegment: true),
      point(3),
      point(40),
      point(41),
    ]) {
      track.add(sample);
    }
    expect(track.segments.map((segment) => segment.length), [2, 2, 2]);
    expect(track.segments[0].last, isNot(track.segments[1].first));
    expect(track.segments[1].last, isNot(track.segments[2].first));
    track.clear();
    expect(track.segments, isEmpty);
    track.add(point(42));
    expect(track.segments.single, [point(42).position]);
  });
}
