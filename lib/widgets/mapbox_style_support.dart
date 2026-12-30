import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;

const mapboxTerrainSourceId = 'krvr-mapbox-terrain-dem';
const skiMapTapRadius = 30.0;

mapbox.RenderedQueryGeometry skiMapTapGeometry(
  mapbox.ScreenCoordinate position,
) => mapbox.RenderedQueryGeometry.fromScreenBox(
  mapbox.ScreenBox(
    min: mapbox.ScreenCoordinate(
      x: (position.x - skiMapTapRadius).clamp(0, double.infinity),
      y: (position.y - skiMapTapRadius).clamp(0, double.infinity),
    ),
    max: mapbox.ScreenCoordinate(
      x: position.x + skiMapTapRadius,
      y: position.y + skiMapTapRadius,
    ),
  ),
);

class SkiMapSourceGuard {
  Object? _slopesKey;
  Object? _labelsKey;
  int _generation = 0;

  void reset() {
    _generation++;
    _slopesKey = null;
    _labelsKey = null;
  }

  void markInstalled(Object key) {
    _slopesKey = key;
    _labelsKey = key;
  }

  Future<void> update({
    required Object key,
    required bool Function() isCurrent,
    required bool Function() canUpdate,
    required Future<void> Function() slopes,
    required Future<void> Function() labels,
  }) async {
    final generation = _generation;
    bool current() => generation == _generation && isCurrent();
    if (!current()) return;
    if (_slopesKey != key) {
      if (!canUpdate()) return;
      await slopes();
      if (!current()) return;
      _slopesKey = key;
    }
    if (_labelsKey != key) {
      if (!canUpdate()) return;
      await labels();
      if (!current()) return;
      _labelsKey = key;
    }
  }
}

Timer scheduleMapboxTerrainDiagnostic(
  mapbox.MapboxMap map, {
  required String styleUri,
  required bool Function() isCurrent,
  DateTime? switchedAt,
}) {
  final elapsed = switchedAt == null
      ? 0
      : DateTime.now().difference(switchedAt).inMilliseconds;
  final delay = Duration(milliseconds: (1500 - elapsed).clamp(0, 1500));
  return Timer(delay, () async {
    if (!isCurrent()) return;
    try {
      final hasDemSource = await map.styleSourceExists(mapboxTerrainSourceId);
      if (!isCurrent()) return;
      final source = await map.getStyleTerrainProperty('source');
      if (!isCurrent()) return;
      final exaggeration = await map.getStyleTerrainProperty('exaggeration');
      if (!isCurrent()) return;
      debugPrint(
        'Mapbox terrain diagnostic: styleURI=$styleUri hasDemSource=$hasDemSource '
        'source=${source.value} sourceKind=${source.kind} '
        'exaggeration=${exaggeration.value} exaggerationKind=${exaggeration.kind}',
      );
    } on Object catch (error, stackTrace) {
      if (isCurrent()) {
        debugPrint(
          'Mapbox terrain diagnostic failed: styleURI=$styleUri error=$error\n$stackTrace',
        );
      }
    }
  });
}

Future<void> upsertMapboxGeoJsonSource(
  mapbox.MapboxMap map,
  String id,
  Map<String, dynamic> data, {
  Map<String, Object> options = const {},
}) async {
  if (data['type'] != 'FeatureCollection' || data['features'] is! List) {
    throw FormatException('GeoJSON source $id requires a FeatureCollection');
  }
  if (!await map.styleSourceExists(id)) {
    // The SDK expects inline GeoJSON as a JSON string in source properties.
    await map.addStyleSource(
      id,
      jsonEncode({
        ...options,
        'type': 'geojson',
        'data': jsonEncode({'type': 'FeatureCollection', 'features': []}),
      }),
    );
  }
  await map.setStyleSourceProperty(id, 'data', jsonEncode(data));
}

class MapboxReliefQueue {
  Future<void> _pending = Future<void>.value();

  Future<bool> apply(
    mapbox.MapboxMap map, {
    required String styleUri,
    required bool enabled,
    required bool Function() isCurrent,
    bool logStatus = false,
  }) {
    final result = _pending.then<bool>((_) async {
      if (!isCurrent()) return false;
      return installMapboxRelief(
        map,
        styleUri: styleUri,
        enabled: enabled,
        logStatus: logStatus,
      );
    });
    _pending = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Mapbox terrain queue failed: $error\n$stackTrace');
      },
    );
    return result;
  }
}

Future<bool> installMapboxRelief(
  mapbox.MapboxMap map, {
  required String styleUri,
  bool enabled = true,
  bool logStatus = false,
}) async {
  bool? hasDemSource;
  var terrainApplied = false;
  final errors = <String>[];
  try {
    hasDemSource = await map.styleSourceExists(mapboxTerrainSourceId);
    if (!hasDemSource) {
      await map.addStyleSource(
        mapboxTerrainSourceId,
        jsonEncode({
          'type': 'raster-dem',
          'url': 'mapbox://mapbox.mapbox-terrain-dem-v1',
          'tileSize': 512,
          'maxzoom': 14,
        }),
      );
      hasDemSource = true;
    }
  } on Object catch (error, stackTrace) {
    errors.add('terrain source setup failed: $error\n$stackTrace');
  }
  if (hasDemSource == true) {
    try {
      await map.setStyleTerrain(
        jsonEncode({
          'source': mapboxTerrainSourceId,
          'exaggeration': enabled ? 0.8 : 0.0,
        }),
      );
      terrainApplied = true;
    } on Object catch (error, stackTrace) {
      errors.add('setTerrain failed: $error\n$stackTrace');
    }
  }
  try {
    // Mapbox marks atmosphere APIs experimental in SDK 3.37.
    // ignore: experimental_member_use
    await map.setStyleAtmosphere(
      // ignore: experimental_member_use
      mapbox.Atmosphere(
        color: 0xFFE3E9EF,
        highColor: 0xFFB5C6D5,
        spaceColor: 0xFF18283C,
        horizonBlend: 0.1,
        starIntensity: 0,
      ),
    );
  } on Object catch (error, stackTrace) {
    errors.add('setAtmosphere failed: $error\n$stackTrace');
  }
  if (logStatus || errors.isNotEmpty) {
    debugPrint(
      'Mapbox terrain: styleURI=$styleUri hasDemSource=$hasDemSource '
      'terrainApplied=${terrainApplied && enabled} '
      'error=${errors.isEmpty ? 'none' : errors.join('\n')}',
    );
  }
  return terrainApplied;
}
