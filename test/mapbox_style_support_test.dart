import 'dart:async';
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
  final sourceWrites = <String, int>{};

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
      sourceWrites[sourceId] = (sourceWrites[sourceId] ?? 0) + 1;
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
  test('piste tap query covers a 30 logical pixel radius', () {
    final geometry = skiMapTapGeometry(mapbox.ScreenCoordinate(x: 100, y: 80));
    expect(geometry, isA<mapbox.ScreenBoxRenderedQueryGeometry>());
    final box = (geometry as mapbox.ScreenBoxRenderedQueryGeometry).box;
    expect((box.min.x, box.min.y, box.max.x, box.max.y), (70, 50, 130, 110));
    final edge = skiMapTapGeometry(
      mapbox.ScreenCoordinate(x: 5, y: 10),
    ) as mapbox.ScreenBoxRenderedQueryGeometry;
    expect((edge.box.min.x, edge.box.min.y), (0, 0));
  });

  test('unchanged resort does not rewrite or re-add Mapbox sources', () async {
    final style = _Style();
    // ignore: invalid_use_of_internal_member
    final map = mapbox.MapboxMap(_Map(style));
    const data = <String, dynamic>{'type': 'FeatureCollection', 'features': []};
    await upsertMapboxGeoJsonSource(map, 'ski-source', data);
    await upsertMapboxGeoJsonSource(map, 'ski-label-source', data);
    final guard = SkiMapSourceGuard()..markInstalled(('solden', null, 1));
    Future<void> sync(Object key) => guard.update(
      key: key,
      isCurrent: () => true,
      canUpdate: () => true,
      slopes: () => upsertMapboxGeoJsonSource(map, 'ski-source', data),
      labels: () => upsertMapboxGeoJsonSource(map, 'ski-label-source', data),
    );
    await sync(('solden', null, 1));
    await sync(('solden', null, 1));
    expect(style.sourceWrites, {'ski-source': 1, 'ski-label-source': 1});
    await sync(('ischgl', null, 2));
    expect(style.sourceWrites, {'ski-source': 2, 'ski-label-source': 2});
    expect(style.sourceAdds.length, 2);
  });

  test('slopes sources update only for a new key or style', () async {
    final guard = SkiMapSourceGuard();
    var slopes = 0;
    var labels = 0;
    Future<void> sync(Object key) => guard.update(
      key: key,
      isCurrent: () => true,
      canUpdate: () => true,
      slopes: () async => slopes++,
      labels: () async => labels++,
    );
    await sync(('solden', null, 1));
    await sync(('solden', null, 1));
    expect((slopes, labels), (1, 1));
    await sync(('ischgl', null, 2));
    await sync(('ischgl', 'blue', 2));
    await sync(('ischgl', 'blue', 3));
    expect((slopes, labels), (4, 4));
    guard.reset();
    await sync(('ischgl', 'blue', 3));
    expect((slopes, labels), (5, 5));
    guard.markInstalled(('solden', null, 1));
    await sync(('solden', null, 1));
    expect((slopes, labels), (5, 5));
  });

  test(
    'slope guard retries failed labels and invalidates in-flight work',
    () async {
      final guard = SkiMapSourceGuard();
      var slopes = 0;
      var labels = 0;
      await expectLater(
        guard.update(
          key: 'a',
          isCurrent: () => true,
          canUpdate: () => true,
          slopes: () async => slopes++,
          labels: () async => throw StateError('failed'),
        ),
        throwsStateError,
      );
      final pending = Completer<void>();
      final update = guard.update(
        key: 'a',
        isCurrent: () => true,
        canUpdate: () => true,
        slopes: () async => slopes++,
        labels: () async {
          labels++;
          await pending.future;
        },
      );
      await Future<void>.delayed(Duration.zero);
      guard.reset();
      pending.complete();
      await update;
      await guard.update(
        key: 'a',
        isCurrent: () => true,
        canUpdate: () => true,
        slopes: () async => slopes++,
        labels: () async => labels++,
      );
      expect((slopes, labels), (2, 2));
    },
  );

  test(
    'a gesture defers labels without repeating a completed slope update',
    () async {
      final guard = SkiMapSourceGuard();
      final pending = Completer<void>();
      var allowed = true;
      var slopes = 0;
      var labels = 0;
      Future<void> sync() => guard.update(
        key: 'resort',
        isCurrent: () => true,
        canUpdate: () => allowed,
        slopes: () async {
          slopes++;
          await pending.future;
        },
        labels: () async => labels++,
      );
      final first = sync();
      allowed = false;
      pending.complete();
      await first;
      expect((slopes, labels), (1, 0));
      allowed = true;
      await sync();
      expect((slopes, labels), (1, 1));
    },
  );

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
        'exaggeration': 0.8,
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
      expect(style.terrain?['exaggeration'], 0.8);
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
