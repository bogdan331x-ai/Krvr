import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:flutter_application_ski/models/history_models.dart';
import 'package:flutter_application_ski/services/ski_activity_analyzer.dart';
import 'package:flutter_application_ski/ski_map_data.dart';

void main() {
  test('classifies ascent and downhill and matches the official piste', () {
    final start = DateTime.utc(2026, 1, 1);
    final points = [
      _point(start, 46, 10, 1000),
      _point(start.add(const Duration(seconds: 10)), 46.001, 10, 1010),
      _point(start.add(const Duration(seconds: 20)), 46.002, 10, 1000),
      _point(start.add(const Duration(seconds: 30)), 46.003, 10, 990),
    ];
    final features = [
      _feature(
        id: 'mathon-piste',
        name: '1a',
        pisteRef: '1a',
        sector: 'Mathon',
        segments: [
          [const LatLng(45.999, 10), const LatLng(46.004, 10)],
        ],
      ),
      _feature(
        id: 'silvretta-piste',
        name: '1a',
        pisteRef: '1a',
        sector: 'Silvretta Arena',
        segments: [
          [const LatLng(45.999, 10), const LatLng(46.004, 10)],
        ],
      ),
      _feature(
        id: 'lift',
        name: 'Gondola',
        aerialway: 'gondola',
        isLift: true,
        segments: [
          [const LatLng(45.999, 10), const LatLng(46.004, 10)],
        ],
      ),
    ];

    final segments = const SkiActivityAnalyzer().analyze(points, features);

    expect(segments, hasLength(2));
    expect(segments.first.type, SkiActivityType.ascent);
    expect(segments.first.liftName, 'Gondola');
    expect(segments.last.type, SkiActivityType.downhill);
    expect(segments.last.pisteRef, '1a');
    expect(segments.last.pisteName, 'Piste 1a');
    expect(segments.last.verticalMeters, 20);
  });

  test('does not bridge activity across a long GPS gap', () {
    final start = DateTime.utc(2026, 1, 1);
    final points = [
      _point(start, 46, 10, 1200),
      _point(start.add(const Duration(seconds: 10)), 46.001, 10, 1190),
      _point(start.add(const Duration(seconds: 40)), 46.002, 10, 1180),
      _point(start.add(const Duration(seconds: 50)), 46.003, 10, 1170),
    ];

    final segments = const SkiActivityAnalyzer().analyze(points, const []);

    expect(segments, hasLength(2));
    expect(
      segments.every((segment) => segment.type == SkiActivityType.downhill),
      isTrue,
    );
    expect(segments.first.endedAt, points[1].time);
    expect(segments.last.startedAt, points[2].time);
  });
}

HistoryPoint _point(
  DateTime time,
  double latitude,
  double longitude,
  double altitude,
) => HistoryPoint(
  position: LatLng(latitude, longitude),
  time: time,
  altitude: altitude,
  speed: 36,
);

SkiMapFeature _feature({
  required String id,
  required String? name,
  String? pisteRef,
  String? aerialway,
  bool isLift = false,
  String sector = 'Silvretta Arena',
  required List<List<LatLng>> segments,
}) => SkiMapFeature(
  id: id,
  name: name,
  ref: null,
  pisteRef: pisteRef,
  pisteType: isLift ? null : 'downhill',
  difficulty: null,
  segmentDifficulties: const [],
  aerialway: aerialway,
  status: 'Open',
  isLift: isLift,
  sector: sector,
  segments: segments,
);
