import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/ski_map_data.dart';
import 'package:flutter_application_ski/widgets/map_mode_selector.dart';
import 'package:flutter_application_ski/widgets/ski_map_style.dart';
import 'package:flutter_application_ski/widgets/telemetry_route_map.dart';

class _FakeMapLibre extends maplibre.MapLibrePlatform {
  final sources = <String, Map<String, dynamic>>{};
  final layers = <String>[];
  final lineProperties = <String, Map<String, dynamic>>{};
  final hillshadeProperties = <String, Map<String, dynamic>>{};
  int sourceAdds = 0;
  int cameraMoves = 0;
  final cameraUpdates = <dynamic>[];

  @override
  Widget buildView(
    Map<String, dynamic> creationParams,
    maplibre.OnPlatformViewCreatedCallback onPlatformViewCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers,
  ) => const SizedBox.expand();

  @override
  Future<void> addSource(
    String sourceId,
    maplibre.SourceProperties properties,
  ) async {}

  @override
  Future<List> getSourceIds() async => [];

  @override
  Future<void> addHillshadeLayer(
    String sourceId,
    String layerId,
    Map<String, dynamic> properties, {
    String? belowLayerId,
    String? sourceLayer,
    double? minzoom,
    double? maxzoom,
  }) async {
    layers.add(layerId);
    hillshadeProperties[layerId] = properties;
  }

  @override
  Future<void> addGeoJsonSource(
    String sourceId,
    Map<String, dynamic> geojson, {
    String? promoteId,
  }) async {
    sourceAdds++;
    sources[sourceId] = geojson;
  }

  @override
  Future<void> setGeoJsonSource(
    String sourceId,
    Map<String, dynamic> geojson,
  ) async {
    sources[sourceId] = geojson;
  }

  @override
  Future<void> addLineLayer(
    String sourceId,
    String layerId,
    Map<String, dynamic> properties, {
    String? belowLayerId,
    String? sourceLayer,
    double? minzoom,
    double? maxzoom,
    dynamic filter,
    required bool enableInteraction,
  }) async {
    layers.add(layerId);
    lineProperties[layerId] = properties;
  }

  @override
  Future<void> addSymbolLayer(
    String sourceId,
    String layerId,
    Map<String, dynamic> properties, {
    String? belowLayerId,
    String? sourceLayer,
    double? minzoom,
    double? maxzoom,
    dynamic filter,
    required bool enableInteraction,
  }) async => layers.add(layerId);

  @override
  Future<void> addCircleLayer(
    String sourceId,
    String layerId,
    Map<String, dynamic> properties, {
    String? belowLayerId,
    String? sourceLayer,
    double? minzoom,
    double? maxzoom,
    dynamic filter,
    required bool enableInteraction,
  }) async => layers.add(layerId);

  @override
  Future<bool?> animateCamera(
    maplibre.CameraUpdate cameraUpdate, {
    Duration? duration,
  }) async {
    cameraMoves++;
    cameraUpdates.add(cameraUpdate.toJson());
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SkiMapFeature feature({
  required String id,
  required String difficulty,
  bool isLift = false,
  List<List<LatLng>> segments = const [
    [LatLng(46, 10), LatLng(46.01, 10.01)],
  ],
}) => SkiMapFeature(
  id: id,
  name: null,
  ref: isLift ? id : null,
  pisteRef: isLift ? null : id,
  pisteType: isLift ? null : 'downhill',
  difficulty: difficulty,
  segmentDifficulties: [difficulty],
  aerialway: isLift ? 'chair_lift' : null,
  status: 'unknown',
  isLift: isLift,
  sector: '',
  segments: segments,
);

void main() {
  test('Light basemap and piste sources preserve colors and numbers', () {
    expect(skiMapLightStyle, 'https://tiles.openfreemap.org/styles/positron');
    final features = [
      feature(id: '37', difficulty: 'easy'),
      feature(id: '38', difficulty: 'intermediate'),
      feature(id: '39', difficulty: 'expert'),
      feature(id: 'L1', difficulty: '', isLift: true),
    ];
    final pistes = telemetryPisteGeoJson(features)['features'] as List;
    expect(pistes, hasLength(3));
    expect(pistes.map((item) => item['properties']['color']), [
      '#60a5fa',
      '#f87171',
      '#070912',
    ]);
    expect(pistes.last['properties']['outline'], '#F6F8FB');
    expect(pistes.first['geometry']['coordinates'], [
      [10.0, 46.0],
      [10.01, 46.01],
    ]);
    final labels = telemetryPisteLabelGeoJson(features)['features'] as List;
    expect(labels.map((item) => item['properties']['label']), [
      '37',
      '38',
      '39',
      'L1',
    ]);
  });

  test('lift source contains only valid lift segments', () {
    final lifts =
        telemetryLiftGeoJson([
              feature(id: 'run', difficulty: 'easy'),
              feature(
                id: 'sinaia-lift',
                difficulty: '',
                isLift: true,
                segments: const [
                  [LatLng(45.35, 25.55), LatLng(45.36, 25.56)],
                  [LatLng(45.37, 25.57)],
                  [],
                ],
              ),
            ])['features']
            as List;
    expect(lifts, hasLength(1));
    expect(lifts.single['id'], 'sinaia-lift|0');
    expect(lifts.single['geometry']['coordinates'], [
      [25.55, 45.35],
      [25.56, 45.36],
    ]);
    expect(telemetryLiftGeoJson([])['features'], isEmpty);
  });

  test('route source preserves breaks and GPS position', () {
    final track =
        telemetryTrackGeoJson(const [
              [LatLng(46, 10), LatLng(46.01, 10.01)],
              [LatLng(46.02, 10.02), LatLng(46.03, 10.03)],
              [LatLng(46.04, 10.04)],
            ])['features']
            as List;
    expect(track, hasLength(2));
    expect(track.first['geometry']['coordinates'].last, [10.01, 46.01]);
    expect(track.last['geometry']['coordinates'].first, [10.02, 46.02]);
    final marker =
        telemetryPositionGeoJson(const LatLng(46, 10))['features'] as List;
    expect(marker.single['geometry']['coordinates'], [10.0, 46.0]);
    expect(telemetryPositionGeoJson(null)['features'], isEmpty);
  });

  test('piste segments retain their own difficulty and fallback color', () {
    final mixed = SkiMapFeature(
      id: 'mixed',
      name: 'Mixed',
      ref: null,
      pisteRef: null,
      pisteType: 'downhill',
      difficulty: 'easy',
      segmentDifficulties: const ['expert', 'intermediate', null],
      aerialway: null,
      status: 'unknown',
      isLift: false,
      sector: '',
      segments: const [
        [LatLng(46, 10), LatLng(46.01, 10)],
        [LatLng(46.01, 10), LatLng(46.02, 10)],
        [LatLng(46.02, 10), LatLng(46.03, 10)],
      ],
    );
    final segments = telemetryPisteGeoJson([mixed])['features'] as List;
    expect(segments.map((item) => item['properties']['color']), [
      '#070912',
      '#f87171',
      '#60a5fa',
    ]);
    expect(segments.first['properties']['outline'], '#F6F8FB');
    expect(segments.last['properties']['outline'], '#101520');
  });

  testWidgets('MapLibre updates route and pistes without moving the camera', (
    tester,
  ) async {
    final previousFactory = maplibre.MapLibrePlatform.createInstance;
    final platform = _FakeMapLibre();
    maplibre.MapLibrePlatform.createInstance = () => platform;
    addTearDown(
      () => maplibre.MapLibrePlatform.createInstance = previousFactory,
    );
    final track = <List<LatLng>>[
      [const LatLng(46, 10), const LatLng(46.01, 10.01)],
    ];
    var revision = 1;
    var position = const LatLng(46, 10);
    var features = [
      feature(id: '37', difficulty: 'easy'),
      feature(id: 'old-lift', difficulty: '', isLift: true),
    ];
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return TelemetryRouteMap(
              position: position,
              fallbackCenter: const LatLng(45, 9),
              trackSegments: track,
              trackRevision: revision,
              features: features,
            );
          },
        ),
      ),
    );
    final map = tester.widget<maplibre.MapLibreMap>(
      find.byType(maplibre.MapLibreMap),
    );
    expect(map.styleString, skiMapLightStyle);
    expect(map.initialCameraPosition!.target.latitude, 46);
    final controller = maplibre.MapLibreMapController(
      maplibrePlatform: platform,
      annotationOrder: const [],
      annotationConsumeTapEvents: const [],
    );
    map.onMapCreated!(controller);
    map.onStyleLoadedCallback!();
    await tester.pumpAndSettle();
    expect(
      platform.sources.keys,
      containsAll([
        'telemetry-pistes',
        'telemetry-lifts',
        'telemetry-labels',
        'telemetry-track',
        'telemetry-position',
      ]),
    );
    expect(
      platform.layers,
      containsAll([
        'telemetry-piste-glow',
        'telemetry-piste-outline',
        'telemetry-piste-lines',
        'telemetry-lift-lines',
        'telemetry-piste-labels',
        'telemetry-track-line',
        'telemetry-position-marker',
      ]),
    );
    expect(
      platform.layers.indexOf('telemetry-piste-glow'),
      lessThan(platform.layers.indexOf('telemetry-piste-outline')),
    );
    expect(
      platform.layers.indexOf('telemetry-piste-lines'),
      lessThan(platform.layers.indexOf('telemetry-track-line')),
    );
    expect(
      platform.layers.indexOf('telemetry-lift-lines'),
      lessThan(platform.layers.indexOf('telemetry-track-line')),
    );
    expect(
      platform.lineProperties['telemetry-lift-lines'],
      containsPair('line-color', skiMapLiftColor),
    );
    expect(
      platform.lineProperties['telemetry-lift-lines'],
      containsPair('line-width', skiMapLiftWidth),
    );
    expect(
      platform.lineProperties['telemetry-lift-lines'],
      containsPair('line-dasharray', skiMapLiftDash),
    );
    expect(platform.lineProperties['telemetry-piste-glow']?['line-color'], [
      'get',
      'color',
    ]);
    expect(
      platform.lineProperties['telemetry-piste-glow']?['line-width'],
      skiPisteGlowWidth,
    );
    expect(
      platform.lineProperties['telemetry-piste-glow']?['line-opacity'],
      skiPisteGlowOpacity,
    );
    expect(
      platform.lineProperties['telemetry-piste-outline']?['line-width'],
      skiPisteOutlineWidth,
    );
    expect(platform.lineProperties['telemetry-piste-outline']?['line-color'], [
      'get',
      'outline',
    ]);
    expect(platform.lineProperties['telemetry-piste-lines']?['line-color'], [
      'get',
      'color',
    ]);
    final adds = platform.sourceAdds;
    map.onStyleLoadedCallback!();
    await tester.pumpAndSettle();
    expect(platform.sourceAdds, adds);
    update(() {
      track.first.add(const LatLng(46.02, 10.02));
      revision++;
      position = const LatLng(46.02, 10.02);
      features = [
        feature(id: 'sinaia-42', difficulty: 'intermediate'),
        feature(id: 'sinaia-lift', difficulty: '', isLift: true),
      ];
    });
    await tester.pumpAndSettle();
    expect(platform.sourceAdds, adds);
    expect(platform.cameraMoves, 0);
    final trackFeatures =
        platform.sources['telemetry-track']!['features'] as List;
    expect(trackFeatures.single['geometry']['coordinates'], hasLength(3));
    final labels = platform.sources['telemetry-labels']!['features'] as List;
    expect(labels.map((label) => label['properties']['label']), [
      'sinaia-42',
      'sinaia-lift',
    ]);
    final pistes = platform.sources['telemetry-pistes']!['features'] as List;
    final lifts = platform.sources['telemetry-lifts']!['features'] as List;
    expect(pistes.single['id'], 'sinaia-42|0');
    expect(lifts.single['id'], 'sinaia-lift|0');
    final markers = platform.sources['telemetry-position']!['features'] as List;
    expect(markers.single['geometry']['coordinates'], [10.02, 46.02]);
    update(() => features = []);
    await tester.pumpAndSettle();
    expect(platform.sources['telemetry-pistes']!['features'], isEmpty);
    expect(platform.sources['telemetry-lifts']!['features'], isEmpty);
    expect(platform.sources['telemetry-labels']!['features'], isEmpty);
    expect(platform.sources['telemetry-track']!['features'], trackFeatures);
    expect(platform.sources['telemetry-position']!['features'], markers);
    expect(platform.cameraMoves, 0);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('map follows the selected mode and recenters a changed fallback', (
    tester,
  ) async {
    final previousFactory = maplibre.MapLibrePlatform.createInstance;
    final platform = _FakeMapLibre();
    maplibre.MapLibrePlatform.createInstance = () => platform;
    addTearDown(
      () => maplibre.MapLibrePlatform.createInstance = previousFactory,
    );
    var mode = MapMode.light;
    var fallback = const LatLng(46, 10);
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return TelemetryRouteMap(
              position: null,
              fallbackCenter: fallback,
              trackSegments: const [],
              trackRevision: 0,
              features: const [],
              mapMode: mode,
              is3DEnabled: true,
            );
          },
        ),
      ),
    );
    final controller = maplibre.MapLibreMapController(
      maplibrePlatform: platform,
      annotationOrder: const [],
      annotationConsumeTapEvents: const [],
    );
    final firstMap = tester.widget<maplibre.MapLibreMap>(
      find.byType(maplibre.MapLibreMap),
    );
    expect(firstMap.initialCameraPosition!.tilt, 60);
    firstMap.onMapCreated!(controller);
    firstMap.onStyleLoadedCallback!();
    await tester.pumpAndSettle();
    update(() => fallback = const LatLng(45.35, 25.55));
    await tester.pumpAndSettle();
    expect(platform.cameraMoves, 1);
    update(() => mode = MapMode.satellite);
    await tester.pump();
    final satellite = tester.widget<maplibre.MapLibreMap>(
      find.byType(maplibre.MapLibreMap),
    );
    expect(satellite.styleString, skiMapStyleString(MapMode.satellite));
    expect(satellite.initialCameraPosition!.target.latitude, 45.35);
    expect(satellite.key, isNot(firstMap.key));
    final satelliteController = maplibre.MapLibreMapController(
      maplibrePlatform: platform,
      annotationOrder: const [],
      annotationConsumeTapEvents: const [],
    );
    satellite.onMapCreated!(satelliteController);
    satellite.onStyleLoadedCallback!();
    await tester.pumpAndSettle();
    expect(
      platform
          .hillshadeProperties['telemetry-hillshade']?['hillshade-exaggeration'],
      0.14,
    );
    expect(platform.sources['telemetry-pistes']!['features'], isEmpty);
    expect(platform.sources['telemetry-lifts']!['features'], isEmpty);
    await tester.pumpWidget(const SizedBox());
    satelliteController.dispose();
    controller.dispose();
  });

  testWidgets('camera follows resort changes but not repeated GPS fixes', (
    tester,
  ) async {
    final previousFactory = maplibre.MapLibrePlatform.createInstance;
    final platform = _FakeMapLibre();
    maplibre.MapLibrePlatform.createInstance = () => platform;
    addTearDown(
      () => maplibre.MapLibrePlatform.createInstance = previousFactory,
    );
    LatLng? position;
    LatLng? resortCenter;
    String? resortId;
    var manual = false;
    var focusRevision = 0;
    var features = <SkiMapFeature>[];
    final track = <List<LatLng>>[
      [const LatLng(46, 10), const LatLng(46.01, 10.01)],
    ];
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return TelemetryRouteMap(
              position: position,
              fallbackCenter: resortCenter,
              resortId: resortId,
              preferResortCenter: manual,
              focusRevision: focusRevision,
              features: features,
              trackSegments: track,
              trackRevision: 1,
            );
          },
        ),
      ),
    );
    final firstMap = tester.widget<maplibre.MapLibreMap>(
      find.byType(maplibre.MapLibreMap),
    );
    expect(firstMap.initialCameraPosition!.target, const maplibre.LatLng(0, 0));
    expect(firstMap.initialCameraPosition!.zoom, 4);
    final controller = maplibre.MapLibreMapController(
      maplibrePlatform: platform,
      annotationOrder: const [],
      annotationConsumeTapEvents: const [],
    );
    firstMap.onMapCreated!(controller);
    firstMap.onStyleLoadedCallback!();
    await tester.pumpAndSettle();

    update(() {
      resortCenter = const LatLng(45, 25);
      resortId = 'selected';
      manual = true;
      focusRevision++;
      features = [
        feature(id: 'selected-run', difficulty: 'easy'),
        feature(id: 'selected-lift', difficulty: '', isLift: true),
      ];
    });
    await tester.pumpAndSettle();
    expect(platform.cameraUpdates.last, [
      'newLatLngZoom',
      [45.0, 25.0],
      14.0,
    ]);
    update(() => position = const LatLng(46, 10));
    await tester.pumpAndSettle();
    expect(platform.cameraMoves, 1);
    expect(
      (platform.sources['telemetry-position']!['features'] as List)
          .single['geometry']['coordinates'],
      [10.0, 46.0],
    );
    expect(platform.sources['telemetry-track']!['features'], hasLength(1));

    update(() {
      position = const LatLng(47, 11);
      resortCenter = const LatLng(47.1, 11.1);
      resortId = 'gps-resort';
      manual = false;
      features = [
        feature(id: 'new-run', difficulty: 'intermediate'),
        feature(id: 'new-lift', difficulty: '', isLift: true),
      ];
    });
    await tester.pumpAndSettle();
    expect(platform.cameraUpdates.last, [
      'newLatLngZoom',
      [47.1, closeTo(11.1, 0.00001)],
      14.0,
    ]);
    expect(
      (platform.sources['telemetry-pistes']!['features'] as List).single['id'],
      'new-run|0',
    );
    expect(
      (platform.sources['telemetry-lifts']!['features'] as List).single['id'],
      'new-lift|0',
    );
    update(() => position = const LatLng(47.01, 11.01));
    await tester.pumpAndSettle();
    expect(platform.cameraMoves, 2);
    expect(platform.sources['telemetry-track']!['features'], hasLength(1));
    update(() {
      manual = true;
      focusRevision++;
    });
    await tester.pumpAndSettle();
    expect(platform.cameraMoves, 3);
    update(() {
      resortId = null;
      resortCenter = null;
      manual = false;
      position = const LatLng(48, 12);
      features = [];
    });
    await tester.pumpAndSettle();
    expect(platform.cameraUpdates.last, [
      'newLatLngZoom',
      [48.0, 12.0],
      14.0,
    ]);
    expect(platform.sources['telemetry-pistes']!['features'], isEmpty);
    expect(platform.sources['telemetry-lifts']!['features'], isEmpty);
    expect(platform.sources['telemetry-track']!['features'], hasLength(1));
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('selected resort is the initial center even with GPS', (
    tester,
  ) async {
    final previousFactory = maplibre.MapLibrePlatform.createInstance;
    maplibre.MapLibrePlatform.createInstance = () => _FakeMapLibre();
    addTearDown(
      () => maplibre.MapLibrePlatform.createInstance = previousFactory,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: TelemetryRouteMap(
          position: LatLng(46, 10),
          fallbackCenter: LatLng(45, 25),
          resortId: 'selected',
          preferResortCenter: true,
          features: [],
          trackSegments: [],
          trackRevision: 0,
        ),
      ),
    );
    final map = tester.widget<maplibre.MapLibreMap>(
      find.byType(maplibre.MapLibreMap),
    );
    expect(map.initialCameraPosition!.target, const maplibre.LatLng(45, 25));
    await tester.pumpWidget(const SizedBox());
  });
}
