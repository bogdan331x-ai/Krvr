import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/screens/history_screen.dart';
import 'package:flutter_application_ski/services/gpx_exporter.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryTileProvider extends TileProvider {
  final _image = MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
    ),
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _image;
}

void main() {
  test('GPX retains real timestamps, altitude and escaped session name', () {
    final points = [
      HistoryPoint(
        position: const LatLng(46.1, 10.2),
        time: DateTime.utc(2026, 1, 2, 3, 4, 5),
        altitude: 1234.5,
        speed: 20,
      ),
      HistoryPoint(
        position: const LatLng(46.2, 10.3),
        time: DateTime.utc(2026, 1, 2, 3, 4, 6),
      ),
    ];
    final gpx = buildSessionGpx('Ski & Snow', points);
    expect(gpx, contains('xmlns="http://www.topografix.com/GPX/1/1"'));
    expect(gpx, contains('<name>Ski &amp; Snow</name>'));
    expect(gpx, contains('<ele>1234.5</ele>'));
    expect(gpx, contains('<time>2026-01-02T03:04:05.000Z</time>'));
    expect(gpx, contains('<trkpt lat="46.2" lon="10.3"><time>'));
    expect(HistoryPoint.fromJson(points.first.toJson())?.altitude, 1234.5);
    final restored = decodeHistoryPoints(encodeHistoryPoints(points));
    expect(
      restored.map((point) => point.time),
      points.map((point) => point.time),
    );
    expect(restored.last.position, points.last.position);
    expect(restored.first.altitude, points.first.altitude);
    expect(() => buildSessionGpx('Empty', []), throwsArgumentError);
  });

  test('Invalid stored GPS samples are rejected', () {
    expect(
      HistoryPoint.fromJson({'lat': 91, 'lng': 10, 'time': '2026-01-01'}),
      isNull,
    );
    expect(
      HistoryPoint.fromJson({'lat': 46, 'lng': 10, 'time': 'invalid'}),
      isNull,
    );
  });

  test('GPX exports GPS gaps as separate track segments', () {
    final start = DateTime.utc(2026, 1, 2, 3);
    final points = [
      for (final second in [0, 5, 26])
        HistoryPoint(
          position: LatLng(46 + second / 111000, 10),
          time: start.add(Duration(seconds: second)),
        ),
    ];

    final gpx = const GpxExporter().fromPoints(name: 'Ski day', points: points);

    expect(RegExp('<trkseg>').allMatches(gpx), hasLength(2));
    expect(RegExp('</trkseg>').allMatches(gpx), hasLength(2));
  });

  test('legacy routes export without invented timestamps or elevation', () {
    final gpx = const GpxExporter().fromRoute(
      name: 'Old & snow',
      route: const [LatLng(46, 10), LatLng(46.1, 180)],
    );
    expect(gpx, contains('<name>Old &amp; snow</name>'));
    expect(gpx, contains('lon="-180.0"'));
    expect(gpx, isNot(contains('<time>')));
    expect(gpx, isNot(contains('<ele>')));
  });

  testWidgets('Selecting a session updates its statistics', (tester) async {
    HistorySession session(String id, double speed) => HistorySession(
      id: id,
      name: 'Ski $id',
      dateLabel: 'Date $id',
      durationLabel: '00:30:00',
      distanceKm: null,
      downhillDistanceKm: 1,
      verticalDropM: 200,
      averageSpeedKmh: speed,
      maxSpeedKmh: 40,
      route: const [],
      samples: const [],
      onDetails: () {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryScreen(sessions: [session('1', 10), session('2', 20)]),
        ),
      ),
    );
    await tester.tap(find.text('Ski 1'));
    await tester.pumpAndSettle();
    expect(find.text('10.0 km/h'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ski 2'));
    await tester.tap(find.text('Ski 2'));
    await tester.pumpAndSettle();
    expect(find.text('20.0 km/h'), findsWidgets);
  });

  testWidgets('session summaries use readable three-column rows on phones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryScreen(
            tileProvider: _MemoryTileProvider(),
            sessions: [
              HistorySession(
                id: 'phone',
                name: 'Ski day',
                dateLabel: 'Today',
                durationLabel: '00:20:00',
                distanceKm: 3,
                downhillDistanceKm: 2,
                verticalDropM: 250,
                averageSpeedKmh: 9,
                maxSpeedKmh: 30,
                route: const [LatLng(46, 10)],
                samples: const [],
                onDetails: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Distance')).dy,
      tester.getTopLeft(find.text('Duration')).dy,
    );
    expect(
      tester.getTopLeft(find.text('Distance')).dy,
      tester.getTopLeft(find.text('Max speed')).dy,
    );
    expect(find.text('Runs (est.)'), findsOneWidget);
    expect(find.text('Vertical'), findsOneWidget);
    expect(find.text('Downhill'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Legacy session warns before exporting untimed GPX', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryScreen(
            tileProvider: _MemoryTileProvider(),
            sessions: [
              HistorySession(
                id: 'legacy',
                name: 'Old session',
                dateLabel: 'Old date',
                durationLabel: '00:01:00',
                distanceKm: null,
                downhillDistanceKm: 1,
                verticalDropM: 10,
                averageSpeedKmh: 10,
                maxSpeedKmh: 20,
                route: const [LatLng(46, 10)],
                samples: const [],
                onDetails: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Old session'));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(795, 550), const Offset(0, -1800));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export GPX'));
    await tester.pumpAndSettle();
    expect(find.text('GPS timestamps unavailable'), findsOneWidget);
    expect(find.textContaining('Strava requires timestamps'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('Touching the chart selects the corresponding map point', (
    tester,
  ) async {
    final points = [
      HistoryPoint(
        position: const LatLng(46.1, 10.2),
        time: DateTime.utc(2026, 1, 1),
        altitude: 1000,
      ),
      HistoryPoint(
        position: const LatLng(46.11, 10.21),
        time: DateTime.utc(2026, 1, 1, 0, 1),
        altitude: 1200,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryScreen(
            tileProvider: _MemoryTileProvider(),
            sessions: [
              HistorySession(
                id: '1',
                name: 'Ski',
                dateLabel: 'Date',
                durationLabel: '00:01:00',
                distanceKm: 1,
                downhillDistanceKm: 1,
                verticalDropM: 0,
                averageSpeedKmh: 10,
                maxSpeedKmh: 20,
                route: points.map((point) => point.position).toList(),
                samples: points,
                onDetails: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ski'));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(795, 550), const Offset(0, -700));
    await tester.pumpAndSettle();
    final chartLabel = find.text('Altitude (m)');
    final labelPosition = tester.getTopLeft(chartLabel);
    await tester.tapAt(labelPosition + const Offset(5, 50));
    await tester.pump();
    expect(find.text('Altitude (m) · 1000.0'), findsOneWidget);
    await tester.dragFrom(const Offset(750, 150), const Offset(0, 900));
    await tester.pump();
    final markers = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect(markers.markers.last.point, points.first.position);
  });
}
