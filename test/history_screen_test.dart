import 'dart:ui' as ui;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/screens/history_screen.dart';
import 'package:flutter_application_ski/services/gpx_exporter.dart';
import 'package:flutter_application_ski/services/weather_service.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:flutter_application_ski/widgets/scroll_edge_fade.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/space_test_fonts.dart';

class _MemoryTileProvider extends TileProvider {
  final _image = MemoryImage(_tileBytes);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _image;
}

late Uint8List _tileBytes;

void main() {
  setUpAll(() async {
    await loadSpaceTestFonts();
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFF111827), BlendMode.src);
    final image = await recorder.endRecording().toImage(1, 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    _tileBytes = data!.buffer.asUint8List();
    image.dispose();
  });
  testWidgets('History search filters names and dd.MM.yyyy dates', (
    tester,
  ) async {
    HistorySession session(String id, String name, String date) =>
        HistorySession(
          id: id,
          name: name,
          dateLabel: date,
          durationLabel: '00:30:00',
          distanceKm: 5,
          downhillDistanceKm: 2,
          verticalDropM: 300,
          averageSpeedKmh: 20,
          maxSpeedKmh: 40,
          route: const [],
          samples: const [],
          onDetails: () {},
        );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: HistoryScreen(
            sessions: [
              session('one', 'Valea Soarelui', '20.12.2026'),
              session('two', 'Furnica', '18.12.2026'),
            ],
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '20.12');
    await tester.pump();
    expect(find.text('Valea Soarelui'), findsOneWidget);
    expect(find.text('Furnica'), findsNothing);
  });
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
          position: LatLng(46 + second * 2 / 111000, 10),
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
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: HistoryScreen(sessions: [session('1', 10), session('2', 20)]),
        ),
      ),
    );
    await tester.tap(find.text('Ski 1'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('history-detail-list')),
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('history-detail-list')),
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    expect(find.text('10.0 km/h'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ski 2'));
    await tester.tap(find.text('Ski 2'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('history-detail-list')),
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('history-detail-list')),
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    expect(find.text('20.0 km/h'), findsWidgets);
  });

  testWidgets('history details cannot collapse below the map', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final points = [
      HistoryPoint(
        position: const LatLng(46, 10),
        time: DateTime.utc(2026, 1, 1),
        altitude: 1000,
      ),
      HistoryPoint(
        position: const LatLng(46.001, 10.001),
        time: DateTime.utc(2026, 1, 1, 0, 0, 10),
        altitude: 1100,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        scrollBehavior: const EdgeFadeScrollBehavior(),
        home: Scaffold(
          body: HistoryScreen(
            tileProvider: _MemoryTileProvider(),
            sessions: [
              HistorySession(
                id: 'fixed-sheet',
                name: 'Ski day',
                dateLabel: 'Today',
                durationLabel: '00:01:00',
                distanceKm: 2,
                downhillDistanceKm: 1,
                verticalDropM: 100,
                averageSpeedKmh: 20,
                maxSpeedKmh: 70,
                route: points.map((point) => point.position).toList(),
                samples: points,
                onDetails: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ski day'));
    await tester.pumpAndSettle();

    final list = find.byKey(const ValueKey('history-detail-list'));
    expect(
      find.descendant(of: list, matching: find.byType(ScrollEdgeFade)),
      findsOneWidget,
    );
    final initialTop = tester.getTopLeft(list).dy;
    final mapRect = tester.getRect(find.byType(FlutterMap));
    await tester.drag(list, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(list).dy, closeTo(initialTop, 0.1));
    expect(tester.getTopLeft(list).dy, lessThanOrEqualTo(mapRect.bottom));
    expect(tester.getRect(find.byType(FlutterMap)), mapRect);

    await tester.drag(list, const Offset(0, -1200));
    await tester.pumpAndSettle();
    await tester.drag(list, const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(find.text('Session splits and timeline'), findsOneWidget);
    await tester.drag(list, const Offset(0, 2500));
    await tester.pumpAndSettle();
    await tester.drag(list, const Offset(0, 2500));
    await tester.pumpAndSettle();
    expect(find.text('Stats'), findsOneWidget);
    expect(tester.getTopLeft(list).dy, lessThanOrEqualTo(initialTop + 0.1));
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
        theme: buildSpaceTheme(),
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
        theme: buildSpaceTheme(),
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
    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share GPX'));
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
        theme: buildSpaceTheme(),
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

  testWidgets('delete requires confirmation and returns to history', (
    tester,
  ) async {
    var deleted = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: StatefulBuilder(
          builder: (context, update) => Scaffold(
            body: HistoryScreen(
              sessions: deleted
                  ? []
                  : [
                      HistorySession(
                        id: 'delete',
                        name: 'Ski day',
                        dateLabel: 'Today',
                        durationLabel: '01:00:00',
                        distanceKm: 5,
                        downhillDistanceKm: 4,
                        verticalDropM: 300,
                        averageSpeedKmh: 20,
                        maxSpeedKmh: 50,
                        route: const [],
                        samples: const [],
                        onDetails: () {},
                        onDelete: () => update(() => deleted = true),
                      ),
                    ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ski day'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(deleted, isFalse);
    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
    expect(find.text('No sessions yet'), findsOneWidget);
  });

  testWidgets('speed chart displays selected speed and recorded weather', (
    tester,
  ) async {
    final points = [
      HistoryPoint(
        position: const LatLng(46, 10),
        time: DateTime.utc(2026, 1, 1),
        altitude: 1000,
        speed: 12,
      ),
      HistoryPoint(
        position: const LatLng(46.001, 10.001),
        time: DateTime.utc(2026, 1, 1, 0, 0, 10),
        altitude: 1100,
        speed: 70,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: HistoryScreen(
            tileProvider: _MemoryTileProvider(),
            sessions: [
              HistorySession(
                id: 'speed',
                name: 'Ski day',
                dateLabel: 'Today',
                durationLabel: '00:01:00',
                distanceKm: 2,
                downhillDistanceKm: 1,
                verticalDropM: 100,
                averageSpeedKmh: 20,
                maxSpeedKmh: 70,
                route: points.map((point) => point.position).toList(),
                samples: points,
                movingSeconds: 30,
                elapsedSeconds: 100,
                weather: const WeatherSnapshot(
                  temperature: -5,
                  humidity: 80,
                  windSpeed: 12,
                  snowDepth: 0.4,
                  code: 71,
                ),
                onDetails: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ski day'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('history-detail-list')),
      const Offset(0, -350),
    );
    await tester.pumpAndSettle();
    expect(find.text('Snow'), findsOneWidget);
    expect(find.textContaining('Wind 12 km/h'), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('history-detail-list')),
      const Offset(0, -1000),
    );
    await tester.pumpAndSettle();
    final chart = tester.getRect(
      find.byKey(const ValueKey('history-chart-Speed (km/h)')),
    );
    await tester.tapAt(Offset(chart.right - 5, chart.center.dy));
    await tester.pump();
    expect(find.text('70.0 km/h'), findsWidgets);
    expect(find.text('Speed (km/h) · 70.0'), findsOneWidget);
    expect(find.text('00:01:40'), findsOneWidget);
  });

  testWidgets('activity preview and stats fit on a small screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: HistoryScreen(
            sessions: [
              HistorySession(
                id: 'preview',
                name: 'A very long mountain resort name',
                dateLabel: '17 Dec 2026',
                durationLabel: '03:40:00',
                distanceKm: 42.5,
                downhillDistanceKm: 38,
                verticalDropM: 1800,
                averageSpeedKmh: 20,
                maxSpeedKmh: 80,
                route: const [],
                samples: const [],
                onDetails: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('A very long mountain resort name'));
    await tester.pumpAndSettle();
    expect(find.text('Stats'), findsOneWidget);
    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share activity'));
    await tester.pumpAndSettle();
    expect(find.text('KRVR'), findsOneWidget);
    expect(find.text('42.50 km'), findsWidgets);
    expect(find.widgetWithText(FilledButton, 'Share activity'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('history-detail-list')),
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('history-detail-list')),
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('sharing produces a GPX file and a PNG activity card', (
    tester,
  ) async {
    final temporary = Directory.systemTemp.createTempSync('krvr-share-test-');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    final shared = <(String, Uint8List)>[];
    messenger.setMockMethodCallHandler(
      pathChannel,
      (call) async => temporary.path,
    );
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      final path = (arguments['paths'] as List).single as String;
      shared.add((path, File(path).readAsBytesSync()));
      return 'shared';
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(pathChannel, null);
      messenger.setMockMethodCallHandler(shareChannel, null);
      temporary.deleteSync(recursive: true);
    });

    final point = HistoryPoint(
      position: const LatLng(46, 10),
      time: DateTime.utc(2026, 1, 1),
      altitude: 1234,
      speed: 20,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: HistoryScreen(
            tileProvider: _MemoryTileProvider(),
            sessions: [
              HistorySession(
                id: 'sharing',
                name: 'Ski day',
                dateLabel: 'Today',
                durationLabel: '01:00:00',
                distanceKm: 5,
                downhillDistanceKm: 4,
                verticalDropM: 300,
                averageSpeedKmh: 20,
                maxSpeedKmh: 50,
                route: [point.position],
                samples: [point],
                onDetails: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ski day'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Share GPX'));
      for (var i = 0; i < 100 && shared.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(shared, hasLength(1));
    expect(shared.first.$1, endsWith('ski-session-sharing.gpx'));
    expect(
      String.fromCharCodes(shared.first.$2),
      contains('<ele>1234.0</ele>'),
    );

    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share activity'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Share activity'));
      for (var i = 0; i < 100 && shared.length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(shared, hasLength(2));
    expect(shared.last.$1, endsWith('krvr-activity-sharing.png'));
    expect(shared.last.$2.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(tester.takeException(), isNull);
  });
}
