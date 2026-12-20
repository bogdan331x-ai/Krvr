import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:mapbox_maps_flutter_platform_interface/mapbox_maps_flutter_platform_interface_internal.dart';

import 'package:flutter_application_ski/widgets/mapbox_style_support.dart';

class _Style implements StylePlatformInterface {
  final sources = <String, Map<String, dynamic>>{};
  Map<String, dynamic>? terrain;
  Map<String, dynamic>? atmosphere;
  bool failSource = false;
  bool failTerrain = false;
  bool failAtmosphere = false;
  bool failTerrainRead = false;
  final terrainReads = <String>[];
  final sourceAdds = <String, Map<String, dynamic>>{};
  final sourceUpdates = <String, Map<String, dynamic>>{};

  @override
  Future<bool> styleSourceExists(String sourceId) async =>
      sources.containsKey(sourceId);

  @override
  Future<void> addStyleSource(String sourceId, String properties) async {
    if (failSource) throw StateError('Could not add source');
    if (sources.containsKey(sourceId)) throw StateError('Duplicate source');
    final source = jsonDecode(properties) as Map<String, dynamic>;
    sources[sourceId] = source;
    sourceAdds[sourceId] = source;
  }

  @override
  Future<void> setStyleSourceProperty(
    String sourceId,
    String property,
    Object value,
  ) async {
    if (!sources.containsKey(sourceId)) throw StateError('Missing source');
    if (property == 'data') {
      sourceUpdates[sourceId] =
          jsonDecode(value as String) as Map<String, dynamic>;
    }
  }

  @override
  Future<void> setStyleTerrain(String properties) async {
    if (failTerrain) throw StateError('terrain failure');
    terrain = jsonDecode(properties) as Map<String, dynamic>;
  }

  @override
  Future<StylePropertyValue> getStyleTerrainProperty(String property) async {
    terrainReads.add(property);
    if (failTerrainRead) throw StateError('terrain read failure');
    final value = terrain?[property];
    return StylePropertyValue(
      value: value,
      kind: value == null
          ? StylePropertyValueKind.UNDEFINED
          : StylePropertyValueKind.CONSTANT,
    );
  }

  @override
  Future<void> setStyleAtmosphere(String? properties) async {
    if (failAtmosphere) throw StateError('atmosphere failure');
    atmosphere = jsonDecode(properties!) as Map<String, dynamic>;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Map implements MapboxMapPlatformInterface {
  _Map(this.style);

  @override
  final StylePlatformInterface style;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'installs DEM terrain and atmospheric sky for the loaded style',
    () async {
      final style = _Style();
      // The SDK exposes this constructor for platform integration tests.
      // ignore: invalid_use_of_internal_member
      final map = mapbox.MapboxMap(_Map(style));
      await installMapboxRelief(map, styleUri: 'test-style');
      final source = style.sources['krvr-mapbox-terrain-dem'];
      expect(source, containsPair('type', 'raster-dem'));
      expect(
        source,
        containsPair('url', 'mapbox://mapbox.mapbox-terrain-dem-v1'),
      );
      expect(source, containsPair('tileSize', 512));
      expect(source, containsPair('maxzoom', 14));
      expect(style.terrain, {
        'source': 'krvr-mapbox-terrain-dem',
        'exaggeration': 1.8,
      });
      expect(style.atmosphere, containsPair('horizon-blend', 0.1));

      style.terrain = null;
      style.atmosphere = null;
      await installMapboxRelief(map, styleUri: 'test-style');
      expect(style.sources, hasLength(1));
      expect(style.terrain?['source'], 'krvr-mapbox-terrain-dem');
      expect(style.atmosphere, isNotNull);
    },
  );

  testWidgets('reads actual terrain after 1.5 seconds and ignores stale maps', (
    tester,
  ) async {
    final style = _Style()
      ..sources[mapboxTerrainSourceId] = {}
      ..terrain = {'source': 'other-source', 'exaggeration': 0.0};
    // ignore: invalid_use_of_internal_member
    final map = mapbox.MapboxMap(_Map(style));
    final messages = <String>[];
    final oldDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) messages.add(message);
    };
    try {
      scheduleMapboxTerrainDiagnostic(
        map,
        styleUri: 'test-style',
        isCurrent: () => true,
      );
      await tester.pump(const Duration(milliseconds: 1499));
      expect(style.terrainReads, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(style.terrainReads, ['source', 'exaggeration']);
      expect(messages.single, contains('styleURI=test-style'));
      expect(messages.single, contains('hasDemSource=true'));
      expect(messages.single, contains('source=other-source'));
      expect(messages.single, contains('exaggeration=0.0'));

      style.terrainReads.clear();
      scheduleMapboxTerrainDiagnostic(
        map,
        styleUri: 'old-style',
        isCurrent: () => false,
      );
      await tester.pump(const Duration(milliseconds: 1500));
      expect(style.terrainReads, isEmpty);
      expect(messages, hasLength(1));
    } finally {
      debugPrint = oldDebugPrint;
    }
  });

  testWidgets('logs diagnostic read errors', (tester) async {
    final style = _Style()..failTerrainRead = true;
    // ignore: invalid_use_of_internal_member
    final map = mapbox.MapboxMap(_Map(style));
    final messages = <String>[];
    final oldDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) messages.add(message);
    };
    try {
      scheduleMapboxTerrainDiagnostic(
        map,
        styleUri: 'test-style',
        isCurrent: () => true,
      );
      await tester.pump(const Duration(milliseconds: 1500));
      expect(messages.single, contains('terrain read failure'));
    } finally {
      debugPrint = oldDebugPrint;
    }
  });

  for (final operation in ['source', 'terrain', 'atmosphere']) {
    test('logs $operation failure without preventing map setup', () async {
      final style = _Style()
        ..failSource = operation == 'source'
        ..failTerrain = operation == 'terrain'
        ..failAtmosphere = operation == 'atmosphere';
      // ignore: invalid_use_of_internal_member
      final map = mapbox.MapboxMap(_Map(style));
      final messages = <String>[];
      final oldDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) messages.add(message);
      };
      try {
        await installMapboxRelief(map, styleUri: 'test-style');
      } finally {
        debugPrint = oldDebugPrint;
      }
      final expectedLog = switch (operation) {
        'source' => 'terrain source setup failed',
        'terrain' => 'setTerrain failed',
        _ => 'setAtmosphere failed',
      };
      expect(messages, hasLength(1));
      expect(messages, contains(contains(expectedLog)));
      expect(style.terrain == null, operation != 'atmosphere');
      expect(style.atmosphere == null, operation == 'atmosphere');
    });
  }

  test('logs one terrain status per installation with the style URI', () async {
    final style = _Style();
    // ignore: invalid_use_of_internal_member
    final map = mapbox.MapboxMap(_Map(style));
    final messages = <String>[];
    final oldDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) messages.add(message);
    };
    try {
      await installMapboxRelief(map, styleUri: 'custom-style', logStatus: true);
      await installMapboxRelief(map, styleUri: 'custom-style', logStatus: true);
    } finally {
      debugPrint = oldDebugPrint;
    }
    expect(messages, hasLength(2));
    for (final message in messages) {
      expect(message, contains('styleURI=custom-style'));
      expect(message, contains('hasDemSource=true'));
      expect(message, contains('terrainApplied=true'));
      expect(message, contains('error=none'));
    }
  });

  test(
    '2D flattens terrain and 3D restores it without adding another source',
    () async {
      final style = _Style();
      // ignore: invalid_use_of_internal_member
      final map = mapbox.MapboxMap(_Map(style));
      await installMapboxRelief(map, styleUri: 'test-style', enabled: false);
      expect(style.terrain?['exaggeration'], 0);
      await installMapboxRelief(map, styleUri: 'test-style', enabled: true);
      expect(style.terrain?['exaggeration'], 1.8);
      expect(style.sourceAdds, hasLength(1));
    },
  );

  test('toggle logs one status and reports a terrain error', () async {
    final style = _Style()..failTerrain = true;
    // ignore: invalid_use_of_internal_member
    final map = mapbox.MapboxMap(_Map(style));
    final messages = <String>[];
    final oldDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) messages.add(message);
    };
    try {
      final applied = await installMapboxRelief(
        map,
        styleUri: 'test-style',
        enabled: false,
        logStatus: true,
      );
      expect(applied, isFalse);
    } finally {
      debugPrint = oldDebugPrint;
    }
    expect(messages, hasLength(1));
    expect(messages.single, contains('styleURI=test-style'));
    expect(messages.single, contains('hasDemSource=true'));
    expect(messages.single, contains('terrainApplied=false'));
    expect(messages.single, contains('setTerrain failed:'));
  });

  test(
    'adds a valid empty GeoJSON source, then updates it without re-adding',
    () async {
      final style = _Style();
      // ignore: invalid_use_of_internal_member
      final map = mapbox.MapboxMap(_Map(style));
      const data = {
        'type': 'FeatureCollection',
        'features': [
          {
            'type': 'Feature',
            'geometry': null,
            'properties': <String, Object>{},
          },
        ],
      };

      await upsertMapboxGeoJsonSource(
        map,
        'resorts',
        data,
        options: {'cluster': true, 'clusterRadius': 55},
      );
      final source = style.sourceAdds['resorts']!;
      expect(source['type'], 'geojson');
      expect(jsonDecode(source['data'] as String), {
        'type': 'FeatureCollection',
        'features': [],
      });
      expect(source['cluster'], true);
      expect(source['clusterRadius'], 55);
      expect(style.sourceUpdates['resorts'], data);

      const empty = {'type': 'FeatureCollection', 'features': []};
      await upsertMapboxGeoJsonSource(map, 'resorts', empty);
      expect(style.sourceAdds, hasLength(1));
      expect(style.sourceUpdates['resorts'], empty);
    },
  );

  test('rejects invalid GeoJSON before adding a source', () async {
    final style = _Style();
    // ignore: invalid_use_of_internal_member
    final map = mapbox.MapboxMap(_Map(style));
    await expectLater(
      upsertMapboxGeoJsonSource(map, 'invalid', {'type': 'Feature'}),
      throwsFormatException,
    );
    expect(style.sources, isEmpty);
  });
}
