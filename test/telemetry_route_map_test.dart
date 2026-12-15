import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/ski_map_data.dart';
import 'package:flutter_application_ski/widgets/ski_map_style.dart';
import 'package:flutter_application_ski/widgets/telemetry_route_map.dart';

class _FakeMapLibre extends maplibre.MapLibrePlatform {
  final sources = <String, Map<String, dynamic>>{};
  final layers = <String>[];
  int sourceAdds = 0;
  int cameraMoves = 0;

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
  }) async => layers.add(layerId);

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
  }) async => layers.add(layerId);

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
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SkiMapFeature feature({
  required String id,
  required String difficulty,
  bool isLift = false,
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
  segments: const [
    [LatLng(46, 10), LatLng(46.01, 10.01)],
  ],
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
    ]);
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
    var features = [feature(id: '37', difficulty: 'easy')];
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
        'telemetry-labels',
        'telemetry-track',
        'telemetry-position',
      ]),
    );
    expect(
      platform.layers,
      containsAll([
        'telemetry-piste-lines',
        'telemetry-piste-labels',
        'telemetry-track-line',
        'telemetry-position-marker',
      ]),
    );
    final adds = platform.sourceAdds;
    map.onStyleLoadedCallback!();
    await tester.pumpAndSettle();
    expect(platform.sourceAdds, adds);
    update(() {
      track.first.add(const LatLng(46.02, 10.02));
      revision++;
      position = const LatLng(46.02, 10.02);
      features = [feature(id: '42', difficulty: 'intermediate')];
    });
    await tester.pumpAndSettle();
    expect(platform.sourceAdds, adds);
    expect(platform.cameraMoves, 0);
    final trackFeatures =
        platform.sources['telemetry-track']!['features'] as List;
    expect(trackFeatures.single['geometry']['coordinates'], hasLength(3));
    final labels = platform.sources['telemetry-labels']!['features'] as List;
    expect(labels.single['properties']['label'], '42');
    final markers = platform.sources['telemetry-position']!['features'] as List;
    expect(markers.single['geometry']['coordinates'], [10.02, 46.02]);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
