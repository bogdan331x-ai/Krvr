import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter_map/flutter_map.dart' as fallback;
import 'package:latlong2/latlong.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:material_ui/material_ui.dart';

import '../config/map_config.dart';
import '../ski_map_data.dart';
import 'mapbox_style_support.dart';

import 'ski_map_style.dart';

Map<String, dynamic> _collection(List<Map<String, dynamic>> features) => {
  'type': 'FeatureCollection',
  'features': features,
};

Map<String, dynamic> _pisteSegment(
  List<SkiMapFeature> features,
  SkiMapFeature feature,
  int index,
) {
  final difficulty = index < feature.segmentDifficulties.length
      ? feature.segmentDifficulties[index]
      : feature.difficulty;
  final resolvedDifficulty = resolveAdjacentSegmentDifficulty(
    features,
    difficulty,
    feature.segments[index].first,
    feature.segments[index].last,
  );
  final color = skiMapDifficultyColor(resolvedDifficulty);
  return {
    'type': 'Feature',
    'id': '${feature.id}|$index',
    'properties': {
      'color': '#${color.toARGB32().toRadixString(16).substring(2)}',
      'outline':
          resolvedDifficulty.toLowerCase().contains('black') ||
              resolvedDifficulty.toLowerCase().contains('expert') ||
              resolvedDifficulty.toLowerCase().contains('severe') ||
              resolvedDifficulty.toLowerCase().contains('noir') ||
              resolvedDifficulty.toLowerCase().contains('advanced') ||
              resolvedDifficulty.toLowerCase().contains('freeride') ||
              resolvedDifficulty.toLowerCase().contains('difficult')
          ? '#F6F8FB'
          : '#101520',
      'name': feature.name ?? '',
      'ref': feature.ref ?? feature.pisteRef ?? '',
      'pisteType': feature.pisteType ?? 'unknown',
      'difficulty': resolvedDifficulty,
    },
    'geometry': {
      'type': 'LineString',
      'coordinates': [
        for (final point in feature.segments[index])
          [point.longitude, point.latitude],
      ],
    },
  };
}

Map<String, dynamic> telemetryPisteGeoJson(List<SkiMapFeature> features) =>
    _collection([
      for (final feature in features)
        if (!feature.isLift)
          for (var i = 0; i < feature.segments.length; i++)
            if (feature.segments[i].length >= 2)
              _pisteSegment(features, feature, i),
    ]);

Map<String, dynamic> telemetryLiftGeoJson(List<SkiMapFeature> features) =>
    _collection([
      for (final feature in features)
        if (feature.isLift)
          for (var i = 0; i < feature.segments.length; i++)
            if (feature.segments[i].length >= 2)
              {
                'type': 'Feature',
                'id': '${feature.id}|$i',
                'properties': <String, dynamic>{},
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    for (final point in feature.segments[i])
                      [point.longitude, point.latitude],
                  ],
                },
              },
    ]);

Map<String, dynamic> telemetryPisteLabelGeoJson(
  List<SkiMapFeature> features,
) => _collection([
  for (final feature in features)
    if (feature.numberRef != null || feature.name?.trim().isNotEmpty == true)
      if (skiMapLabelPosition(feature) case final point?)
        {
          'type': 'Feature',
          'id': feature.id,
          'properties': {'label': feature.numberRef ?? feature.name!.trim()},
          'geometry': {
            'type': 'Point',
            'coordinates': [point.longitude, point.latitude],
          },
        },
]);

double _trackOpacity(int index, int count) =>
    count == 1 ? 0.95 : 0.55 + 0.4 * index / (count - 1);

Map<String, dynamic> telemetryTrackGeoJson(List<List<LatLng>> segments) {
  final drawable = segments.where((segment) => segment.length >= 2).toList();
  return _collection([
    for (var index = 0; index < drawable.length; index++)
      {
        'type': 'Feature',
        'properties': {'opacity': _trackOpacity(index, drawable.length)},
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            for (final point in drawable[index])
              [point.longitude, point.latitude],
          ],
        },
      },
  ]);
}

Map<String, dynamic> telemetryPositionGeoJson(LatLng? position) => _collection([
  if (position != null)
    {
      'type': 'Feature',
      'properties': <String, dynamic>{},
      'geometry': {
        'type': 'Point',
        'coordinates': [position.longitude, position.latitude],
      },
    },
]);

class TelemetryRouteMap extends StatefulWidget {
  const TelemetryRouteMap({
    super.key,
    required this.position,
    required this.fallbackCenter,
    required this.trackSegments,
    required this.trackRevision,
    required this.features,
    this.resortId,
    this.preferResortCenter = false,
    this.focusRevision = 0,
    this.is3DEnabled = false,
  });

  final LatLng? position;
  final LatLng? fallbackCenter;
  final String? resortId;
  final bool preferResortCenter;
  final int focusRevision;
  final List<List<LatLng>> trackSegments;
  final int trackRevision;
  final List<SkiMapFeature> features;
  final bool is3DEnabled;

  @override
  State<TelemetryRouteMap> createState() => _TelemetryRouteMapState();
}

class _TelemetryRouteMapState extends State<TelemetryRouteMap> {
  mapbox.MapboxMap? _controller;
  final fallback.MapController _fallbackController = fallback.MapController();
  bool _fallbackReady = false;
  bool _usingFallback = false;
  bool _checkingToken = true;
  late mapbox.CameraViewportState _initialViewport;
  int _styleEpoch = 0;
  bool _styleLoaded = false;
  Timer? _loadTimer;
  Timer? _terrainDiagnosticTimer;
  final MapboxReliefQueue _reliefQueue = MapboxReliefQueue();
  bool _perspectiveDirty = false;
  bool _perspectiveUpdating = false;
  bool _styleReady = false;
  bool _installing = false;
  bool _refreshing = false;
  bool _pistesDirty = true;
  bool _trackDirty = true;
  bool _positionDirty = true;
  bool _centerOnFirstFix = false;
  bool _centerOnFallbackChange = false;
  bool _centerOnResortChange = false;
  String? _error;
  int _generation = 0;

  String get _styleUri => MapConfig.monochromeStyleUrl;

  @override
  void initState() {
    super.initState();
    _captureInitialViewport();
    unawaited(_selectRenderer(_generation));
  }

  void _captureInitialViewport() {
    final center = widget.preferResortCenter
        ? widget.fallbackCenter ?? widget.position
        : widget.position ?? widget.fallbackCenter;
    final target = center ?? const LatLng(0, 0);
    _initialViewport = mapbox.CameraViewportState(
      center: mapbox.Point(
        coordinates: mapbox.Position(target.longitude, target.latitude),
      ),
      zoom: center == null ? 4 : 14,
      pitch: widget.is3DEnabled ? 60 : 0,
    );
  }

  Future<void> _selectRenderer(int generation) async {
    final supported =
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    if (!supported) {
      _showFallback('Mapbox is unavailable on this platform.', generation);
      return;
    }
    try {
      final token = await mapbox.MapboxOptions.accessToken;
      if (!mounted || generation != _generation) return;
      if (token.isEmpty) {
        _showFallback(
          MapConfig.accessToken.isEmpty
              ? MapConfig.missingAccessTokenMessage
              : 'Mapbox access token is unavailable.',
          generation,
        );
        return;
      }
      setState(() => _checkingToken = false);
      _startLoadTimer();
    } on Object catch (error, stackTrace) {
      debugPrint('Telemetry map token check failed: $error\n$stackTrace');
      _showFallback('Mapbox configuration could not be loaded.', generation);
    }
  }

  void _showFallback(String message, int generation) {
    if (!mounted || generation != _generation) return;
    _loadTimer?.cancel();
    _terrainDiagnosticTimer?.cancel();
    _generation++;
    _styleEpoch++;
    _controller = null;
    _styleReady = false;
    _styleLoaded = false;
    _installing = false;
    _refreshing = false;
    _captureInitialViewport();
    setState(() {
      _checkingToken = false;
      _usingFallback = true;
      _fallbackReady = false;
      _error = message;
    });
  }

  void _refreshFallbackCamera() {
    if (!_usingFallback || !_fallbackReady) return;
    LatLng? target;
    double zoom = 14;
    if (_centerOnResortChange) {
      target = widget.resortId == null
          ? widget.position
          : widget.fallbackCenter;
      _centerOnResortChange = _centerOnFirstFix = _centerOnFallbackChange =
          false;
    } else if (_centerOnFirstFix) {
      target = widget.position;
      zoom = 15;
      _centerOnFirstFix = _centerOnFallbackChange = false;
    } else if (_centerOnFallbackChange) {
      target = widget.position == null ? widget.fallbackCenter : null;
      _centerOnFallbackChange = false;
    }
    if (target != null) _fallbackController.move(target, zoom);
  }

  void _startLoadTimer() {
    _loadTimer?.cancel();
    _loadTimer = Timer(const Duration(seconds: 18), () {
      if (mounted && !_styleReady) {
        _showFallback('Map could not be loaded.', _generation);
      }
    });
  }

  @override
  void didUpdateWidget(covariant TelemetryRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.is3DEnabled != widget.is3DEnabled) {
      _terrainDiagnosticTimer?.cancel();
      _perspectiveDirty = true;
      unawaited(_syncPerspective());
    }
    if (!identical(oldWidget.features, widget.features)) _pistesDirty = true;
    if (oldWidget.trackRevision != widget.trackRevision) _trackDirty = true;
    if (oldWidget.position != widget.position) {
      _positionDirty = true;
      if (oldWidget.position == null &&
          widget.position != null &&
          !widget.preferResortCenter) {
        _centerOnFirstFix = true;
      }
    }
    if (oldWidget.resortId != widget.resortId ||
        oldWidget.focusRevision != widget.focusRevision) {
      _centerOnResortChange = true;
    }
    if (widget.position == null &&
        oldWidget.fallbackCenter != widget.fallbackCenter) {
      _centerOnFallbackChange = true;
    }
    if (_usingFallback) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshFallbackCamera();
      });
    } else {
      unawaited(_refreshSources());
    }
  }

  void _onStyleLoaded(int generation) {
    if (!mounted || generation != _generation) return;
    _terrainDiagnosticTimer?.cancel();
    if (_perspectiveUpdating) _perspectiveDirty = true;
    _styleEpoch++;
    _styleLoaded = true;
    _styleReady = false;
    _startLoadTimer();
    unawaited(_installStyle(generation));
  }

  Future<void> _installStyle(int generation) async {
    final controller = _controller;
    if (controller == null ||
        !_styleLoaded ||
        _installing ||
        generation != _generation) {
      return;
    }
    final epoch = _styleEpoch;
    _installing = true;
    void checkStyle() {
      if (!mounted ||
          generation != _generation ||
          epoch != _styleEpoch ||
          !identical(controller, _controller)) {
        throw const _StaleStyle();
      }
    }

    Future<void> addSource(
      String id,
      Map<String, dynamic> data, {
      Map<String, Object> options = const {},
    }) async {
      checkStyle();
      await upsertMapboxGeoJsonSource(controller, id, data, options: options);
      checkStyle();
    }

    Future<void> addLayer(
      String id,
      String type,
      String source,
      Map<String, Object> paint, {
      Map<String, Object>? layout,
      double? minzoom,
    }) async {
      checkStyle();
      if (await controller.styleLayerExists(id)) {
        if (layout != null) {
          for (final entry in layout.entries) {
            await controller.setStyleLayerProperty(id, entry.key, entry.value);
          }
        }
        for (final entry in paint.entries) {
          await controller.setStyleLayerProperty(id, entry.key, entry.value);
        }
        checkStyle();
        return;
      }
      checkStyle();
      await controller.addStyleLayer(
        jsonEncode({
          'id': id,
          'type': type,
          'source': source,
          'paint': paint,
          'layout': ?layout,
          'minzoom': ?minzoom,
        }),
        null,
      );
    }

    try {
      final pisteGeoJson = telemetryPisteGeoJson(widget.features);
      final pisteFeatures = pisteGeoJson['features'];
      if (pisteFeatures is List) {
        for (final item in pisteFeatures) {
          if (item is! Map) continue;
          final properties = item['properties'];
          final geometry = item['geometry'];
          if (properties is! Map || geometry is! Map) continue;
          final name = properties['name']?.toString().toLowerCase() ?? '';
          final ref = properties['ref']?.toString() ?? '';
          if (!name.contains('valea soarelui') &&
              !name.contains('variant') &&
              !ref.contains('17')) {
            continue;
          }
          final coordinates = geometry['coordinates'];
          if (coordinates is! List || coordinates.length < 2) continue;
          final start = coordinates.first;
          final end = coordinates.last;
          debugPrint(
            'Telemetry Mapbox target featureId=${item['id']} '
            'name=${properties['name']} ref=$ref '
            'pisteType=${properties['pisteType']} '
            'start=$start end=$end',
          );
        }
      }
      await addSource('telemetry-pistes', pisteGeoJson);
      await addSource('telemetry-lifts', telemetryLiftGeoJson(widget.features));
      await addSource(
        'telemetry-labels',
        telemetryPisteLabelGeoJson(widget.features),
      );
      await addSource(
        'telemetry-track',
        telemetryTrackGeoJson(widget.trackSegments),
        options: const {'tolerance': 0, 'maxzoom': 22},
      );
      await addSource(
        'telemetry-position',
        telemetryPositionGeoJson(widget.position),
      );
      await addLayer(
        'telemetry-piste-glow',
        'line',
        'telemetry-pistes',
        {
          'line-color': ['get', 'color'],
          'line-width': skiPisteGlowWidth,
          'line-opacity': skiPisteGlowOpacity,
        },
        layout: const {'line-cap': 'round', 'line-join': 'round'},
      );
      await addLayer(
        'telemetry-piste-outline',
        'line',
        'telemetry-pistes',
        {
          'line-color': ['get', 'outline'],
          'line-width': skiPisteOutlineWidth,
          'line-opacity': skiPisteOutlineOpacity,
        },
        layout: const {'line-cap': 'round', 'line-join': 'round'},
      );
      await addLayer(
        'telemetry-piste-lines',
        'line',
        'telemetry-pistes',
        {
          'line-color': ['get', 'color'],
          'line-width': skiPisteLineWidth,
          'line-opacity': skiPisteLineOpacity,
        },
        layout: const {'line-cap': 'round', 'line-join': 'round'},
      );
      await addLayer(
        'telemetry-lift-lines',
        'line',
        'telemetry-lifts',
        {
          'line-color': skiMapLiftColor,
          'line-width': skiMapLiftWidth,
          'line-opacity': 1,
          'line-dasharray': skiMapLiftDash,
        },
        layout: const {'line-cap': 'round', 'line-join': 'round'},
      );
      await addLayer(
        'telemetry-piste-labels',
        'symbol',
        'telemetry-labels',
        {
          'text-color': '#F6F8FB',
          'text-halo-color': '#101520',
          'text-halo-width': 1.5,
        },
        layout: {
          'text-field': ['get', 'label'],
          'text-font': ['Open Sans Regular', 'Arial Unicode MS Regular'],
          'text-size': 11,
          'text-allow-overlap': false,
        },
        minzoom: 12.5,
      );
      await addLayer(
        'telemetry-track-line',
        'line',
        'telemetry-track',
        {
          'line-color': '#FF7A1A',
          'line-width': 1.6,
          'line-opacity': ['get', 'opacity'],
        },
        layout: const {'line-cap': 'round', 'line-join': 'round'},
      );
      await addLayer(
        'telemetry-position-marker',
        'circle',
        'telemetry-position',
        {
          'circle-radius': 8,
          'circle-color': '#FF7A1A',
          'circle-stroke-color': '#FFFFFF',
          'circle-stroke-width': 2,
          'circle-pitch-alignment': 'viewport',
          'circle-pitch-scale': 'viewport',
        },
      );
      checkStyle();
      await _reliefQueue.apply(
        controller,
        styleUri: _styleUri,
        enabled: widget.is3DEnabled,
        isCurrent: () =>
            mounted &&
            generation == _generation &&
            epoch == _styleEpoch &&
            identical(controller, _controller),
      );
      checkStyle();
      _loadTimer?.cancel();
      _styleReady = true;
      _terrainDiagnosticTimer = scheduleMapboxTerrainDiagnostic(
        controller,
        styleUri: _styleUri,
        isCurrent: () =>
            mounted &&
            _styleReady &&
            generation == _generation &&
            epoch == _styleEpoch &&
            identical(controller, _controller),
      );
      _pistesDirty = _trackDirty = _positionDirty = true;
      setState(() => _error = null);
      unawaited(_refreshSources());
      if (_perspectiveDirty) unawaited(_syncPerspective());
    } on _StaleStyle {
      // A newer style or map has replaced this installation.
    } on Object catch (error, stackTrace) {
      debugPrint('Telemetry map setup failed: $error\n$stackTrace');
      if (mounted && generation == _generation && epoch == _styleEpoch) {
        _loadTimer?.cancel();
        _showFallback('Map layers could not be loaded.', generation);
      }
    } finally {
      if (generation == _generation) {
        _installing = false;
        if (epoch != _styleEpoch) unawaited(_installStyle(generation));
      }
    }
  }

  Future<void> _syncPerspective() async {
    final controller = _controller;
    if (!mounted ||
        !_styleReady ||
        controller == null ||
        _perspectiveUpdating) {
      return;
    }
    final generation = _generation;
    final epoch = _styleEpoch;
    bool isCurrent() =>
        mounted &&
        _styleReady &&
        generation == _generation &&
        epoch == _styleEpoch &&
        identical(controller, _controller);
    _perspectiveUpdating = true;
    try {
      while (_perspectiveDirty && isCurrent()) {
        _perspectiveDirty = false;
        final enabled = widget.is3DEnabled;
        final applied = await _reliefQueue.apply(
          controller,
          styleUri: _styleUri,
          enabled: enabled,
          isCurrent: isCurrent,
        );
        if (!isCurrent()) return;
        if (enabled != widget.is3DEnabled) {
          _perspectiveDirty = true;
          continue;
        }
        if (!applied) {
          setState(() => _error = 'Map terrain could not be updated.');
          return;
        }
        await controller.easeTo(
          mapbox.CameraOptions(pitch: enabled ? 60 : 0),
          null,
        );
      }
    } on Object catch (error, stackTrace) {
      debugPrint('Telemetry perspective update failed: $error\n$stackTrace');
      if (isCurrent()) {
        setState(() => _error = 'Map perspective could not be updated.');
      }
    } finally {
      _perspectiveUpdating = false;
      if (_perspectiveDirty && mounted && _styleReady) {
        unawaited(_syncPerspective());
      }
    }
  }

  Future<void> _refreshSources() async {
    final controller = _controller;
    if (!mounted || !_styleReady || controller == null || _refreshing) return;
    _refreshing = true;
    final generation = _generation;
    final epoch = _styleEpoch;
    void checkStyle() {
      if (!mounted ||
          generation != _generation ||
          epoch != _styleEpoch ||
          !_styleReady) {
        throw const _StaleStyle();
      }
    }

    try {
      while (mounted &&
          generation == _generation &&
          epoch == _styleEpoch &&
          _styleReady &&
          (_pistesDirty ||
              _trackDirty ||
              _positionDirty ||
              _centerOnFirstFix ||
              _centerOnFallbackChange ||
              _centerOnResortChange)) {
        if (_pistesDirty) {
          _pistesDirty = false;
          await controller.setStyleSourceProperty(
            'telemetry-pistes',
            'data',
            jsonEncode(telemetryPisteGeoJson(widget.features)),
          );
          checkStyle();
          await controller.setStyleSourceProperty(
            'telemetry-lifts',
            'data',
            jsonEncode(telemetryLiftGeoJson(widget.features)),
          );
          checkStyle();
          await controller.setStyleSourceProperty(
            'telemetry-labels',
            'data',
            jsonEncode(telemetryPisteLabelGeoJson(widget.features)),
          );
        }
        checkStyle();
        if (_trackDirty) {
          _trackDirty = false;
          await controller.setStyleSourceProperty(
            'telemetry-track',
            'data',
            jsonEncode(telemetryTrackGeoJson(widget.trackSegments)),
          );
        }
        checkStyle();
        if (_positionDirty) {
          _positionDirty = false;
          await controller.setStyleSourceProperty(
            'telemetry-position',
            'data',
            jsonEncode(telemetryPositionGeoJson(widget.position)),
          );
        }
        checkStyle();
        if (_centerOnResortChange) {
          _centerOnResortChange = false;
          _centerOnFirstFix = false;
          _centerOnFallbackChange = false;
          final center = widget.resortId == null
              ? widget.position
              : widget.fallbackCenter;
          if (center != null) {
            await controller.easeTo(
              mapbox.CameraOptions(
                center: mapbox.Point(
                  coordinates: mapbox.Position(
                    center.longitude,
                    center.latitude,
                  ),
                ),
                zoom: 14,
                pitch: widget.is3DEnabled && widget.resortId != null
                    ? 60
                    : null,
              ),
              null,
            );
          }
        }
        if (_centerOnFirstFix) {
          _centerOnFirstFix = false;
          _centerOnFallbackChange = false;
          final position = widget.position;
          if (position != null) {
            await controller.easeTo(
              mapbox.CameraOptions(
                center: mapbox.Point(
                  coordinates: mapbox.Position(
                    position.longitude,
                    position.latitude,
                  ),
                ),
                zoom: 15,
              ),
              null,
            );
          }
        }
        if (_centerOnFallbackChange) {
          _centerOnFallbackChange = false;
          if (widget.position == null && widget.fallbackCenter != null) {
            final center = widget.fallbackCenter!;
            await controller.easeTo(
              mapbox.CameraOptions(
                center: mapbox.Point(
                  coordinates: mapbox.Position(
                    center.longitude,
                    center.latitude,
                  ),
                ),
                zoom: 14,
              ),
              null,
            );
          }
        }
      }
    } on _StaleStyle {
      // A newer style will refresh all sources.
    } on Object catch (error, stackTrace) {
      debugPrint('Telemetry map update failed: $error\n$stackTrace');
      if (mounted && generation == _generation && epoch == _styleEpoch) {
        _showFallback('Could not update the route map.', generation);
      }
    } finally {
      if (generation == _generation) {
        _refreshing = false;
        if (epoch != _styleEpoch && _styleReady) unawaited(_refreshSources());
      }
    }
  }

  Future<void> _configureMap(
    mapbox.MapboxMap controller,
    int generation,
  ) async {
    try {
      await controller.setBounds(
        mapbox.CameraBoundsOptions(minZoom: 4, maxZoom: 23, maxPitch: 85),
      );
      await controller.compass.updateSettings(
        mapbox.CompassSettings(enabled: false),
      );
    } on Object catch (error, stackTrace) {
      debugPrint('Telemetry map configuration failed: $error\n$stackTrace');
      if (mounted && generation == _generation) {
        _showFallback('Map could not be loaded.', generation);
      }
    }
  }

  void _resetMap() {
    _terrainDiagnosticTimer?.cancel();
    _generation++;
    _controller = null;
    _styleEpoch++;
    _styleLoaded = false;
    _styleReady = false;
    _installing = false;
    _refreshing = false;
    _centerOnFirstFix = false;
    _centerOnFallbackChange = false;
    _centerOnResortChange = false;
    _error = null;
    _checkingToken = true;
    _usingFallback = false;
    _fallbackReady = false;
    _loadTimer?.cancel();
    _captureInitialViewport();
    unawaited(_selectRenderer(_generation));
  }

  void _retry() => setState(_resetMap);

  @override
  void dispose() {
    _generation++;
    _loadTimer?.cancel();
    _terrainDiagnosticTimer?.cancel();
    _controller = null;
    _fallbackController.dispose();
    super.dispose();
  }

  Widget _buildFallback() {
    final initial = _initialViewport.center!.coordinates;
    final trackSegments = widget.trackSegments
        .where((segment) => segment.length >= 2)
        .toList();
    return Stack(
      children: [
        fallback.FlutterMap(
          key: ValueKey('fallback-$_generation'),
          mapController: _fallbackController,
          options: fallback.MapOptions(
            initialCenter: LatLng(
              initial.lat.toDouble(),
              initial.lng.toDouble(),
            ),
            initialZoom: _initialViewport.zoom!,
            minZoom: 4,
            maxZoom: 23,
            onMapReady: () {
              _fallbackReady = true;
              _refreshFallbackCamera();
            },
          ),
          children: [
            fallback.TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.flutter_application_ski',
            ),
            fallback.PolylineLayer(
              polylines: [
                for (final feature in widget.features)
                  for (var i = 0; i < feature.segments.length; i++)
                    if (feature.segments[i].length >= 2)
                      fallback.Polyline(
                        points: feature.segments[i],
                        pattern: feature.isLift
                            ? fallback.StrokePattern.dashed(segments: [6, 6])
                            : const fallback.StrokePattern.solid(),
                        strokeWidth: feature.isLift
                            ? skiMapLiftWidth
                            : skiPisteLineWidth,
                        color: feature.isLift
                            ? const Color(0xFFC77626)
                            : skiMapDifficultyColor(
                                resolveAdjacentSegmentDifficulty(
                                  widget.features,
                                  i < feature.segmentDifficulties.length
                                      ? feature.segmentDifficulties[i]
                                      : feature.difficulty,
                                  feature.segments[i].first,
                                  feature.segments[i].last,
                                ),
                              ),
                      ),
              ],
            ),
            fallback.PolylineLayer(
              simplificationTolerance: 0,
              polylines: [
                for (var index = 0; index < trackSegments.length; index++)
                  fallback.Polyline(
                    points: trackSegments[index],
                    strokeWidth: 1.6,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                    color: const Color(0xFFFF7A1A).withValues(
                      alpha: _trackOpacity(index, trackSegments.length),
                    ),
                  ),
              ],
            ),
            fallback.MarkerLayer(
              markers: [
                for (final feature in widget.features)
                  if (feature.numberRef != null ||
                      feature.name?.trim().isNotEmpty == true)
                    if (skiMapLabelPosition(feature) case final point?)
                      fallback.Marker(
                        point: point,
                        width: 80,
                        height: 24,
                        child: Text(
                          feature.numberRef ?? feature.name!.trim(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFF6F8FB),
                            shadows: [
                              Shadow(color: Color(0xFF101520), blurRadius: 3),
                            ],
                          ),
                        ),
                      ),
                if (widget.position case final position?)
                  fallback.Marker(
                    point: position,
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    rotate: true,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF7A1A),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFFFFFFF),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          bottom: 2,
          right: 4,
          child: ColoredBox(
            color: const Color(0xCCFFFFFF),
            child: Text(
              '© OpenStreetMap contributors',
              style: const TextStyle(fontSize: 10, color: Color(0xFF101520)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final generation = _generation;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_usingFallback)
          _buildFallback()
        else if (!_checkingToken)
          mapbox.MapWidget(
            key: ValueKey(generation),
            // Lets the glass tab bar blur the map behind it.
            textureView: true,
            // ignore: experimental_member_use
            androidHostingMode: mapbox.AndroidPlatformViewHostingMode.TLHC_VD,
            styleUri: _styleUri,
            viewport: _initialViewport,
            onMapCreated: (controller) {
              if (generation != _generation || !mounted) return;
              _controller = controller;
              unawaited(_configureMap(controller, generation));
              unawaited(_installStyle(generation));
            },
            onStyleLoadedListener: (_) => _onStyleLoaded(generation),
            onMapLoadErrorListener: (event) {
              if (!mounted || generation != _generation) return;
              debugPrint(
                'Telemetry map load failed (${event.sourceId ?? event.type}): ${event.message}',
              );
              if (event.type == mapbox.MapLoadErrorType.STYLE ||
                  (event.type == mapbox.MapLoadErrorType.SOURCE &&
                      event.sourceId != mapboxTerrainSourceId)) {
                _showFallback('Map could not be loaded.', generation);
              }
            },
          ),
        if (_error != null)
          Positioned(
            top: 125,
            left: 16,
            right: 16,
            child: Material(
              color: const Color(0xEE101629),
              borderRadius: BorderRadius.circular(8),
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        _error!,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  TextButton(onPressed: _retry, child: const Text('Retry')),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _StaleStyle {
  const _StaleStyle();
}
