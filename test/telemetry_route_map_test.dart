import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_map/flutter_map.dart' as fallback;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
// The SDK exposes its platform interfaces separately for test implementations.
// ignore: depend_on_referenced_packages
import 'package:mapbox_maps_flutter_platform_interface/mapbox_maps_flutter_platform_interface_internal.dart'
    as platform_interface;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/ski_map_data.dart';
import 'package:flutter_application_ski/config/map_config.dart';
import 'package:flutter_application_ski/widgets/ski_map_style.dart';
import 'package:flutter_application_ski/widgets/telemetry_route_map.dart';

base class _FakePlatform extends platform_interface.MapboxMapsFlutterPlatform {
  @override
  final _FakeMapboxOptions mapboxOptions = _FakeMapboxOptions();

  @override
  Widget buildView({
    required String styleUri,
    platform_interface.PlatformMapCreatedCallback? onMapCreated,
    mapbox.ViewportState? viewport,
    mapbox.ViewportTransition? viewportTransition,
    void Function(bool)? viewportTransitionCompletion,
    void Function(mapbox.MapEvent)? onMapEvent,
    mapbox.MapOptions? mapOptions,
    bool? textureView,
    // ignore: experimental_member_use
    required mapbox.AndroidPlatformViewHostingMode androidHostingMode,
    Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers,
    bool? isOpaque = true,
  }) => const SizedBox.expand();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMapboxOptions
    implements platform_interface.MapboxOptionsPlatformInterface {
  String token = 'test-token';

  @override
  Future<String> getAccessToken() async => token;

  @override
  void setAccessToken(String token) => this.token = token;
}

class _FakeStyle implements platform_interface.StylePlatformInterface {
  final sources = <String, Map<String, dynamic>>{};
  final sourceOptions = <String, Map<String, dynamic>>{};
  final layers = <String>[];
  final lineProperties = <String, Map<String, dynamic>>{};
  final lineLayouts = <String, Map<String, dynamic>>{};
  int sourceAdds = 0;
  int reliefInstalls = 0;
  bool failRelief = false;
  bool resetTerrainOnLayerAdd = false;
  Completer<void>? nextTerrainDelay;
  Map<String, dynamic>? terrain;
  Map<String, dynamic>? atmosphere;

  @override
  Future<bool> styleSourceExists(String sourceId) async =>
      sources.containsKey(sourceId);

  @override
  Future<void> addStyleSource(String sourceId, String properties) async {
    if (sources.containsKey(sourceId)) throw StateError('Duplicate source');
    final source = jsonDecode(properties) as Map<String, dynamic>;
    sourceOptions[sourceId] = Map.of(source);
    if (sourceId.startsWith('telemetry-')) {
      final data = jsonDecode(source['data'] as String) as Map<String, dynamic>;
      if (data['type'] != 'FeatureCollection' || data['features'] is! List) {
        throw StateError('GeoJSON source requires a FeatureCollection');
      }
      sourceAdds++;
    }
    sources[sourceId] = source;
  }

  @override
  Future<void> setStyleSourceProperty(
    String sourceId,
    String property,
    Object value,
  ) async {
    if (property == 'data') {
      if (!sources.containsKey(sourceId)) throw StateError('Missing source');
      sources[sourceId] = jsonDecode(value as String) as Map<String, dynamic>;
    }
  }

  @override
  Future<bool> styleLayerExists(String layerId) async =>
      layers.contains(layerId);

  @override
  Future<void> setStyleLayerProperty(
    String layerId,
    String property,
    Object value,
  ) async {
    final layout = lineLayouts[layerId]!;
    if (layout.containsKey(property)) {
      layout[property] = value;
    } else {
      lineProperties[layerId]![property] = value;
    }
  }

  @override
  Future<void> addStyleLayer(
    String properties,
    mapbox.LayerPosition? position,
  ) async {
    final layer = jsonDecode(properties) as Map<String, dynamic>;
    if (resetTerrainOnLayerAdd) terrain = null;
    final id = layer['id'] as String;
    layers.add(id);
    lineProperties[id] = layer['paint'] as Map<String, dynamic>;
    lineLayouts[id] = (layer['layout'] as Map<String, dynamic>? ?? {});
  }

  @override
  Future<void> setStyleTerrain(String properties) async {
    if (failRelief) throw StateError('relief failure');
    final delay = nextTerrainDelay;
    nextTerrainDelay = null;
    if (delay != null) await delay.future;
    reliefInstalls++;
    terrain = jsonDecode(properties) as Map<String, dynamic>;
  }

  @override
  Future<mapbox.StylePropertyValue> getStyleTerrainProperty(
    String property,
  ) async {
    final value = terrain?[property];
    return mapbox.StylePropertyValue(
      value: value,
      kind: value == null
          ? mapbox.StylePropertyValueKind.UNDEFINED
          : mapbox.StylePropertyValueKind.CONSTANT,
    );
  }

  @override
  Future<void> setStyleAtmosphere(String? properties) async {
    atmosphere = jsonDecode(properties!) as Map<String, dynamic>;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCompass
    implements platform_interface.CompassSettingsPlatformInterface {
  @override
  Future<void> updateSettings(mapbox.CompassSettings settings) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMap implements platform_interface.MapboxMapPlatformInterface {
  @override
  final _FakeStyle style = _FakeStyle();
  @override
  final _FakeCompass compass = _FakeCompass();
  final cameraUpdates = <mapbox.CameraOptions>[];
  mapbox.CameraBoundsOptions? bounds;
  int get cameraMoves => cameraUpdates.length;
  @override
  Future<void> setBounds(mapbox.CameraBoundsOptions options) async {
    bounds = options;
  }

  @override
  Future<void> easeTo(
    mapbox.CameraOptions camera,
    mapbox.MapAnimationOptions? options,
  ) async {
    cameraUpdates.add(camera);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

mapbox.MapboxMap _controller(_FakeMap platform) {
  // The SDK exposes this constructor for its platform implementations.
  // ignore: invalid_use_of_internal_member
  return mapbox.MapboxMap(platform);
}

mapbox.StyleLoadedEventData _styleEvent() {
  final now = DateTime.now();
  return mapbox.StyleLoadedEventData(
    timeInterval: mapbox.EventTimeInterval(begin: now, end: now),
  );
}

void _useFakePlatform() {
  platform_interface.MapboxMapsFlutterPlatform.instance = _FakePlatform();
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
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

List<num?> _cameraValues(mapbox.CameraOptions camera) => [
  camera.center?.coordinates.lat,
  camera.center?.coordinates.lng,
  camera.zoom,
];

void main() {
  test('Light basemap and piste sources preserve colors and numbers', () {
    expect(MapConfig.monochromeStyleUrl, startsWith('mapbox://styles/'));
    final features = [
      feature(id: '37', difficulty: 'easy'),
      feature(id: '38', difficulty: 'intermediate'),
      feature(id: '39', difficulty: 'expert'),
      feature(id: '40', difficulty: 'freeride'),
      feature(id: 'L1', difficulty: '', isLift: true),
    ];
    final pistes = telemetryPisteGeoJson(features)['features'] as List;
    expect(pistes, hasLength(4));
    expect(pistes.map((item) => item['properties']['color']), [
      '#60a5fa',
      '#f87171',
      '#070912',
      '#070912',
    ]);
    expect(pistes[2]['properties']['outline'], '#F6F8FB');
    expect(pistes.first['geometry']['coordinates'], [
      [10.0, 46.0],
      [10.01, 46.01],
    ]);
    final labels = telemetryPisteLabelGeoJson(features)['features'] as List;
    expect(labels.map((item) => item['properties']['label']), [
      '37',
      '38',
      '39',
      '40',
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
    expect(
      track.first['properties']['opacity'],
      lessThan(track.last['properties']['opacity']),
    );
    final marker =
        telemetryPositionGeoJson(const LatLng(46, 10))['features'] as List;
    expect(marker.single['geometry']['coordinates'], [10.0, 46.0]);
    expect(telemetryPositionGeoJson(null)['features'], isEmpty);
  });

  test('route source keeps ten nearby tracks and every recorded point', () {
    final segments = List.generate(
      10,
      (run) => List.generate(
        6,
        (point) => LatLng(46 + point * 0.00001, 10 + run * 0.00001),
      ),
    );
    final features = telemetryTrackGeoJson(segments)['features'] as List;
    expect(features, hasLength(10));
    for (var index = 0; index < segments.length; index++) {
      expect(features[index]['geometry']['coordinates'], [
        for (final point in segments[index]) [point.longitude, point.latitude],
      ]);
    }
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
      '#f87171',
    ]);
    expect(segments.first['properties']['outline'], '#F6F8FB');
    expect(segments.last['properties']['outline'], '#101520');
  });

  testWidgets('Mapbox updates route and pistes without moving the camera', (
    tester,
  ) async {
    _useFakePlatform();
    final mapPlatform = _FakeMap()..style.resetTerrainOnLayerAdd = true;
    final platform = mapPlatform.style;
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
              is3DEnabled: true,
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    final map = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    expect(map.styleUri, MapConfig.monochromeStyleUrl);
    expect(find.text('© OpenStreetMap contributors'), findsNothing);
    expect(
      (map.viewport as mapbox.CameraViewportState).center!.coordinates.lat,
      46,
    );
    final controller = _controller(mapPlatform);
    map.onMapCreated!(controller);
    map.onStyleLoadedListener!(_styleEvent());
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
      platform.lineProperties['telemetry-position-marker'],
      containsPair('circle-pitch-alignment', 'viewport'),
    );
    expect(
      platform.lineProperties['telemetry-position-marker'],
      containsPair('circle-pitch-scale', 'viewport'),
    );
    expect(
      platform.lineProperties['telemetry-lift-lines'],
      containsPair('line-width', skiMapLiftWidth),
    );
    expect(
      platform.lineProperties['telemetry-lift-lines'],
      containsPair('line-dasharray', skiMapLiftDash),
    );
    expect(platform.sourceOptions['telemetry-track']?['tolerance'], 0);
    expect(platform.sourceOptions['telemetry-track']?['maxzoom'], 22);
    expect(platform.lineProperties['telemetry-track-line']?['line-width'], 1.6);
    expect(platform.lineProperties['telemetry-track-line']?['line-opacity'], [
      'get',
      'opacity',
    ]);
    expect(platform.layers, isNot(contains('telemetry-track-outline')));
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
    for (final id in [
      'telemetry-piste-glow',
      'telemetry-piste-outline',
      'telemetry-piste-lines',
      'telemetry-lift-lines',
      'telemetry-track-line',
    ]) {
      expect(platform.lineLayouts[id]?['line-cap'], 'round');
      expect(platform.lineLayouts[id]?['line-join'], 'round');
    }
    final adds = platform.sourceAdds;
    expect(platform.reliefInstalls, 1);
    expect(
      platform.sources['krvr-mapbox-terrain-dem'],
      containsPair('url', 'mapbox://mapbox.mapbox-terrain-dem-v1'),
    );
    expect(
      platform.sources['krvr-mapbox-terrain-dem'],
      containsPair('tileSize', 512),
    );
    expect(
      platform.sources['krvr-mapbox-terrain-dem'],
      containsPair('maxzoom', 14),
    );
    expect(platform.terrain, {
      'source': 'krvr-mapbox-terrain-dem',
      'exaggeration': 0.8,
    });
    expect(platform.atmosphere, isNotNull);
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
    expect(mapPlatform.cameraMoves, 0);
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
    expect(mapPlatform.cameraMoves, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('3D changes terrain and pitch without recreating the map', (
    tester,
  ) async {
    _useFakePlatform();
    final mapPlatform = _FakeMap()..style.resetTerrainOnLayerAdd = true;
    final platform = mapPlatform.style;
    var is3D = true;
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
              is3DEnabled: is3D,
            );
          },
        ),
      ),
    );
    final controller = _controller(mapPlatform);
    await tester.pump();
    final firstMap = tester.widget<mapbox.MapWidget>(
      find.byType(mapbox.MapWidget),
    );
    expect((firstMap.viewport as mapbox.CameraViewportState).pitch, 60);
    firstMap.onMapCreated!(controller);
    firstMap.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    update(() => fallback = const LatLng(45.35, 25.55));
    await tester.pumpAndSettle();
    expect(mapPlatform.cameraMoves, 1);
    final sourceAdds = platform.sourceAdds;
    update(() => is3D = false);
    await tester.pumpAndSettle();
    final flat = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    expect(flat.key, firstMap.key);
    expect(flat.styleUri, MapConfig.monochromeStyleUrl);
    expect(platform.sourceAdds, sourceAdds);
    expect(platform.terrain?['exaggeration'], 0);
    expect(mapPlatform.cameraUpdates.last.pitch, 0);
    update(() => is3D = true);
    await tester.pumpAndSettle();
    expect(
      tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget)).key,
      firstMap.key,
    );
    expect(platform.sourceAdds, sourceAdds);
    expect(platform.terrain?['exaggeration'], 0.8);
    expect(mapPlatform.cameraUpdates.last.pitch, 60);
    final delayedTerrain = Completer<void>();
    platform.nextTerrainDelay = delayedTerrain;
    update(() => is3D = false);
    await tester.pump();
    update(() => is3D = true);
    await tester.pump();
    delayedTerrain.complete();
    await tester.pumpAndSettle();
    expect(platform.terrain?['exaggeration'], 0.8);
    expect(mapPlatform.cameraUpdates.last.pitch, 60);
    expect(
      tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget)).key,
      firstMap.key,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('camera follows resort changes but not repeated GPS fixes', (
    tester,
  ) async {
    _useFakePlatform();
    final mapPlatform = _FakeMap();
    final platform = mapPlatform.style;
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
              is3DEnabled: true,
            );
          },
        ),
      ),
    );
    await tester.pump();
    final firstMap = tester.widget<mapbox.MapWidget>(
      find.byType(mapbox.MapWidget),
    );
    expect(
      (firstMap.viewport as mapbox.CameraViewportState).center!.coordinates
          .toList(),
      [0, 0],
    );
    expect((firstMap.viewport as mapbox.CameraViewportState).zoom, 4);
    final controller = _controller(mapPlatform);
    firstMap.onMapCreated!(controller);
    firstMap.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    expect(mapPlatform.bounds?.maxPitch, greaterThanOrEqualTo(60));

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
    expect(_cameraValues(mapPlatform.cameraUpdates.last), [45.0, 25.0, 14.0]);
    expect(mapPlatform.cameraUpdates.last.pitch, 60);
    update(() => position = const LatLng(46, 10));
    await tester.pumpAndSettle();
    expect(mapPlatform.cameraMoves, 1);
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
    expect(_cameraValues(mapPlatform.cameraUpdates.last), [
      47.1,
      closeTo(11.1, 0.00001),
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
    expect(mapPlatform.cameraMoves, 2);
    expect(platform.sources['telemetry-track']!['features'], hasLength(1));
    update(() {
      manual = true;
      focusRevision++;
    });
    await tester.pumpAndSettle();
    expect(mapPlatform.cameraMoves, 3);
    update(() {
      resortId = null;
      resortCenter = null;
      manual = false;
      position = const LatLng(48, 12);
      features = [];
    });
    await tester.pumpAndSettle();
    expect(_cameraValues(mapPlatform.cameraUpdates.last), [48.0, 12.0, 14.0]);
    expect(platform.sources['telemetry-pistes']!['features'], isEmpty);
    expect(platform.sources['telemetry-lifts']!['features'], isEmpty);
    expect(platform.sources['telemetry-track']!['features'], hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('selected resort is the initial center even with GPS', (
    tester,
  ) async {
    _useFakePlatform();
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
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    final map = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    expect(
      (map.viewport as mapbox.CameraViewportState).center!.coordinates.toList(),
      [25, 45],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('style reload reinstalls relief and overlays', (tester) async {
    _useFakePlatform();
    final fake = _FakeMap();
    await tester.pumpWidget(
      const MaterialApp(
        home: TelemetryRouteMap(
          position: null,
          fallbackCenter: LatLng(46, 10),
          trackSegments: [],
          trackRevision: 0,
          features: [],
        ),
      ),
    );
    await tester.pump();
    final map = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    map.onMapCreated!(_controller(fake));
    map.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    expect(fake.style.reliefInstalls, 1);
    fake.style.sources.clear();
    fake.style.layers.clear();
    map.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    expect(fake.style.reliefInstalls, 2);
    expect(
      fake.style.sources.keys,
      containsAll(['krvr-mapbox-terrain-dem', 'telemetry-track']),
    );
    expect(fake.style.layers, contains('telemetry-track-line'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('repeated style event reuses existing sources and layers', (
    tester,
  ) async {
    _useFakePlatform();
    mapbox.MapboxOptions.setAccessToken('test-token');
    final fake = _FakeMap();
    await tester.pumpWidget(
      MaterialApp(
        home: TelemetryRouteMap(
          position: null,
          fallbackCenter: const LatLng(46, 10),
          trackSegments: const [],
          trackRevision: 0,
          features: [feature(id: 'run', difficulty: 'easy')],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    final map = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    map.onMapCreated!(_controller(fake));
    map.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    final sourceAdds = fake.style.sourceAdds;
    final layerCount = fake.style.layers.length;
    fake.style.sources['telemetry-pistes'] = {
      'type': 'FeatureCollection',
      'features': [],
    };
    fake.style.lineLayouts['telemetry-piste-glow']!['line-cap'] = 'butt';

    map.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    expect(fake.style.sourceAdds, sourceAdds);
    expect(fake.style.layers, hasLength(layerCount));
    expect(fake.style.sources['telemetry-pistes']!['features'], isNotEmpty);
    expect(
      fake.style.lineLayouts['telemetry-piste-glow']!['line-cap'],
      'round',
    );
    expect(find.byType(mapbox.MapWidget), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('missing token and desktop use attributed fallback', (
    tester,
  ) async {
    _useFakePlatform();
    mapbox.MapboxOptions.setAccessToken('');
    final tracks = List.generate(
      10,
      (run) => List.generate(
        6,
        (point) => LatLng(46 + point * 0.00001, 10 + run * 0.00001),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TelemetryRouteMap(
          position: const LatLng(46, 10),
          fallbackCenter: const LatLng(45, 9),
          trackSegments: tracks,
          trackRevision: 1,
          features: [feature(id: 'run', difficulty: 'easy')],
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(mapbox.MapWidget), findsNothing);
    expect(find.byType(fallback.FlutterMap), findsOneWidget);
    expect(find.textContaining('MAPBOX_ACCESS_TOKEN'), findsOneWidget);
    expect(find.textContaining('--dart-define-from-file='), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    final layers = tester.widgetList<fallback.PolylineLayer>(
      find.byType(fallback.PolylineLayer),
    ).toList();
    expect(layers, hasLength(2));
    expect(layers.first.polylines, hasLength(1));
    expect(layers.last.simplificationTolerance, 0);
    expect(layers.last.polylines, hasLength(10));
    for (var index = 0; index < tracks.length; index++) {
      expect(layers.last.polylines[index].points, tracks[index]);
    }
    final line = layers.last.polylines.first;
    expect(line.strokeWidth, 1.6);
    expect(line.useStrokeWidthInMeter, isFalse);
    expect(line.strokeCap, StrokeCap.round);
    expect(line.strokeJoin, StrokeJoin.round);
    expect(line.color.a, lessThan(layers.last.polylines.last.color.a));
    final map = tester.widget<fallback.FlutterMap>(
      find.byType(fallback.FlutterMap),
    );
    map.mapController!.move(const LatLng(46, 10), 20);
    await tester.pump();
    final zoomed = tester.widgetList<fallback.PolylineLayer>(
      find.byType(fallback.PolylineLayer),
    ).last;
    expect(zoomed.simplificationTolerance, 0);
    expect(zoomed.polylines.map((line) => line.points.length), everyElement(6));
    expect(zoomed.polylines.map((line) => line.strokeWidth), everyElement(1.6));
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await tester.pumpWidget(
      const MaterialApp(
        home: TelemetryRouteMap(
          position: null,
          fallbackCenter: LatLng(46, 10),
          trackSegments: [],
          trackRevision: 0,
          features: [],
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(fallback.FlutterMap), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(
      find.text('Mapbox is unavailable on this platform.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('relief failure keeps the Mapbox map and overlays', (
    tester,
  ) async {
    _useFakePlatform();
    final fake = _FakeMap()..style.failRelief = true;
    await tester.pumpWidget(
      const MaterialApp(
        home: TelemetryRouteMap(
          position: null,
          fallbackCenter: LatLng(46, 10),
          trackSegments: [],
          trackRevision: 0,
          features: [],
        ),
      ),
    );
    await tester.pump();
    final map = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    map.onMapCreated!(_controller(fake));
    map.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    expect(find.byType(mapbox.MapWidget), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsNothing);
    expect(find.text('Map layers could not be loaded.'), findsNothing);
    expect(fake.style.layers, contains('telemetry-track-line'));
    expect(fake.style.atmosphere, isNotNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('terrain source load failure does not switch to fallback', (
    tester,
  ) async {
    _useFakePlatform();
    final fake = _FakeMap();
    await tester.pumpWidget(
      const MaterialApp(
        home: TelemetryRouteMap(
          position: null,
          fallbackCenter: LatLng(46, 10),
          trackSegments: [],
          trackRevision: 0,
          features: [],
        ),
      ),
    );
    await tester.pump();
    final map = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    map.onMapCreated!(_controller(fake));
    map.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    map.onMapLoadErrorListener!(
      mapbox.MapLoadingErrorEventData(
        type: mapbox.MapLoadErrorType.SOURCE,
        sourceId: 'krvr-mapbox-terrain-dem',
        message: 'terrain unavailable',
        timestamp: 0,
      ),
    );
    await tester.pump();
    expect(find.byType(mapbox.MapWidget), findsOneWidget);
    expect(find.byType(fallback.FlutterMap), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final type in [
    mapbox.MapLoadErrorType.STYLE,
    mapbox.MapLoadErrorType.SOURCE,
  ]) {
    testWidgets('$type failure remains visible over fallback', (tester) async {
      _useFakePlatform();
      await tester.pumpWidget(
        const MaterialApp(
          home: TelemetryRouteMap(
            position: null,
            fallbackCenter: null,
            trackSegments: [],
            trackRevision: 0,
            features: [],
          ),
        ),
      );
      await tester.pump();
      final map = tester.widget<mapbox.MapWidget>(
        find.byType(mapbox.MapWidget),
      );
      map.onMapLoadErrorListener!(
        mapbox.MapLoadingErrorEventData(
          type: type,
          message: 'loading failed',
          timestamp: 0,
        ),
      );
      await tester.pump();
      expect(find.text('Map could not be loaded.'), findsOneWidget);
      expect(find.byType(fallback.FlutterMap), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('transient errors retain the map once the style loads', (
    tester,
  ) async {
    _useFakePlatform();
    final fake = _FakeMap();
    await tester.pumpWidget(
      const MaterialApp(
        home: TelemetryRouteMap(
          position: null,
          fallbackCenter: null,
          trackSegments: [],
          trackRevision: 0,
          features: [],
        ),
      ),
    );
    await tester.pump();
    final map = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    for (final type in [
      mapbox.MapLoadErrorType.TILE,
      mapbox.MapLoadErrorType.GLYPHS,
      mapbox.MapLoadErrorType.SPRITE,
    ]) {
      map.onMapLoadErrorListener!(
        mapbox.MapLoadingErrorEventData(
          type: type,
          message: 'temporary failure',
          timestamp: 0,
        ),
      );
    }
    await tester.pump();
    expect(find.byType(mapbox.MapWidget), findsOneWidget);
    expect(find.byType(fallback.FlutterMap), findsNothing);
    expect(find.text('© OpenStreetMap contributors'), findsNothing);
    map.onMapCreated!(_controller(fake));
    map.onStyleLoadedListener!(_styleEvent());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 19));
    expect(find.byType(mapbox.MapWidget), findsOneWidget);
    expect(find.text('Map could not be loaded.'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('transient error still permits a load timeout', (tester) async {
    _useFakePlatform();
    await tester.pumpWidget(
      const MaterialApp(
        home: TelemetryRouteMap(
          position: null,
          fallbackCenter: null,
          trackSegments: [],
          trackRevision: 0,
          features: [],
        ),
      ),
    );
    await tester.pump();
    final map = tester.widget<mapbox.MapWidget>(find.byType(mapbox.MapWidget));
    map.onMapLoadErrorListener!(
      mapbox.MapLoadingErrorEventData(
        type: mapbox.MapLoadErrorType.TILE,
        message: 'temporary failure',
        timestamp: 0,
      ),
    );
    await tester.pump(const Duration(seconds: 17));
    expect(find.byType(mapbox.MapWidget), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Map could not be loaded.'), findsOneWidget);
    expect(find.byType(fallback.FlutterMap), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
