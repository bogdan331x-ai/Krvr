import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:material_ui/material_ui.dart';

import '../ski_map_data.dart';
import 'map_mode_selector.dart';
import 'ski_map_art.dart';
import 'ski_map_relief.dart';
import 'ski_map_style.dart';

Map<String, dynamic> _collection(List<Map<String, dynamic>> features) => {
  'type': 'FeatureCollection',
  'features': features,
};

Map<String, dynamic> _pisteSegment(SkiMapFeature feature, int index) {
  final difficulty = index < feature.segmentDifficulties.length
      ? feature.segmentDifficulties[index] ?? feature.difficulty
      : feature.difficulty;
  final color = skiMapDifficultyColor(difficulty);
  return {
    'type': 'Feature',
    'id': '${feature.id}|$index',
    'properties': {
      'color': '#${color.toARGB32().toRadixString(16).substring(2)}',
      'outline': color == skiMapHardColor ? '#F6F8FB' : '#101520',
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
            if (feature.segments[i].length >= 2) _pisteSegment(feature, i),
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

Map<String, dynamic> telemetryTrackGeoJson(List<List<LatLng>> segments) =>
    _collection([
      for (final segment in segments)
        if (segment.length >= 2)
          {
            'type': 'Feature',
            'properties': <String, dynamic>{},
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                for (final point in segment) [point.longitude, point.latitude],
              ],
            },
          },
    ]);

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
    this.mapMode = MapMode.light,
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
  final MapMode mapMode;
  final bool is3DEnabled;

  @override
  State<TelemetryRouteMap> createState() => _TelemetryRouteMapState();
}

class _TelemetryRouteMapState extends State<TelemetryRouteMap> {
  maplibre.MapLibreMapController? _controller;
  Timer? _loadTimer;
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

  @override
  void initState() {
    super.initState();
    _startLoadTimer();
  }

  void _startLoadTimer() {
    _loadTimer?.cancel();
    _loadTimer = Timer(const Duration(seconds: 18), () {
      if (mounted && !_styleReady) {
        setState(() => _error = 'Map could not be loaded.');
      }
    });
  }

  @override
  void didUpdateWidget(covariant TelemetryRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mapMode != widget.mapMode ||
        oldWidget.is3DEnabled != widget.is3DEnabled) {
      _resetMap();
      return;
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
    unawaited(_refreshSources());
  }

  Future<void> _installStyle(int generation) async {
    final controller = _controller;
    if (controller == null ||
        _installing ||
        _styleReady ||
        generation != _generation) {
      return;
    }
    _installing = true;
    try {
      await controller.addSource(
        'telemetry-dem',
        const maplibre.RasterDemSourceProperties(
          tiles: [
            'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png',
          ],
          tileSize: 256,
          maxzoom: 15,
          encoding: 'terrarium',
          attribution: 'Elevation © AWS Terrain Tiles / Mapzen',
        ),
      );
      await controller.addHillshadeLayer(
        'telemetry-dem',
        'telemetry-hillshade',
        skiMapHillshade(widget.mapMode),
      );
      if ((await controller.getSourceIds()).contains('openmaptiles')) {
        await controller.addImage(
          'telemetry-forest-pattern',
          await renderForestPattern(),
        );
        await controller.addFillLayer(
          'openmaptiles',
          'telemetry-forest',
          const maplibre.FillLayerProperties(
            fillPattern: 'telemetry-forest-pattern',
            fillOpacity: 0.8,
          ),
          sourceLayer: 'landcover',
          minzoom: 11,
          filter: const [
            '==',
            ['get', 'class'],
            'wood',
          ],
          enableInteraction: false,
        );
      }
      await controller.addGeoJsonSource(
        'telemetry-pistes',
        telemetryPisteGeoJson(widget.features),
      );
      await controller.addGeoJsonSource(
        'telemetry-lifts',
        telemetryLiftGeoJson(widget.features),
      );
      await controller.addGeoJsonSource(
        'telemetry-labels',
        telemetryPisteLabelGeoJson(widget.features),
      );
      await controller.addGeoJsonSource(
        'telemetry-track',
        telemetryTrackGeoJson(widget.trackSegments),
      );
      await controller.addGeoJsonSource(
        'telemetry-position',
        telemetryPositionGeoJson(widget.position),
      );
      await controller.addLineLayer(
        'telemetry-pistes',
        'telemetry-piste-glow',
        const maplibre.LineLayerProperties(
          lineColor: ['get', 'color'],
          lineWidth: skiPisteGlowWidth,
          lineOpacity: skiPisteGlowOpacity,
        ),
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'telemetry-pistes',
        'telemetry-piste-outline',
        const maplibre.LineLayerProperties(
          lineColor: ['get', 'outline'],
          lineWidth: skiPisteOutlineWidth,
          lineOpacity: skiPisteOutlineOpacity,
        ),
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'telemetry-pistes',
        'telemetry-piste-lines',
        const maplibre.LineLayerProperties(
          lineColor: ['get', 'color'],
          lineWidth: skiPisteLineWidth,
          lineOpacity: skiPisteLineOpacity,
        ),
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'telemetry-lifts',
        'telemetry-lift-lines',
        const maplibre.LineLayerProperties(
          lineColor: skiMapLiftColor,
          lineWidth: skiMapLiftWidth,
          lineOpacity: 1,
          lineDasharray: skiMapLiftDash,
        ),
        enableInteraction: false,
      );
      await controller.addSymbolLayer(
        'telemetry-labels',
        'telemetry-piste-labels',
        const maplibre.SymbolLayerProperties(
          textField: ['get', 'label'],
          textFont: ['Noto Sans Regular'],
          textSize: 11,
          textColor: '#F6F8FB',
          textHaloColor: '#101520',
          textHaloWidth: 1.5,
          textAllowOverlap: false,
        ),
        minzoom: 12.5,
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'telemetry-track',
        'telemetry-track-outline',
        const maplibre.LineLayerProperties(
          lineColor: '#101629',
          lineWidth: 9,
          lineOpacity: 0.67,
        ),
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'telemetry-track',
        'telemetry-track-line',
        const maplibre.LineLayerProperties(lineColor: '#FF7A1A', lineWidth: 5),
        enableInteraction: false,
      );
      await controller.addCircleLayer(
        'telemetry-position',
        'telemetry-position-marker',
        const maplibre.CircleLayerProperties(
          circleRadius: 8,
          circleColor: '#FF7A1A',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 2,
        ),
        enableInteraction: false,
      );
      if (kIsWeb) {
        await controller.setTerrain(
          skiMapTerrain(
            widget.mapMode,
            enabled: widget.is3DEnabled,
            source: 'telemetry-dem',
          ),
        );
      }
      if (!mounted ||
          generation != _generation ||
          !identical(controller, _controller)) {
        return;
      }
      _loadTimer?.cancel();
      _styleReady = true;
      _pistesDirty = _trackDirty = _positionDirty = true;
      setState(() => _error = null);
      unawaited(_refreshSources());
    } on Object catch (error, stackTrace) {
      debugPrint('Telemetry map setup failed: $error\n$stackTrace');
      if (mounted && generation == _generation) {
        _loadTimer?.cancel();
        setState(() => _error = 'Map layers could not be loaded.');
      }
    } finally {
      if (generation == _generation) _installing = false;
    }
  }

  Future<void> _refreshSources() async {
    final controller = _controller;
    if (!mounted || !_styleReady || controller == null || _refreshing) return;
    _refreshing = true;
    final generation = _generation;
    try {
      while (mounted &&
          generation == _generation &&
          (_pistesDirty ||
              _trackDirty ||
              _positionDirty ||
              _centerOnFirstFix ||
              _centerOnFallbackChange ||
              _centerOnResortChange)) {
        if (_pistesDirty) {
          _pistesDirty = false;
          await controller.setGeoJsonSource(
            'telemetry-pistes',
            telemetryPisteGeoJson(widget.features),
          );
          await controller.setGeoJsonSource(
            'telemetry-lifts',
            telemetryLiftGeoJson(widget.features),
          );
          await controller.setGeoJsonSource(
            'telemetry-labels',
            telemetryPisteLabelGeoJson(widget.features),
          );
        }
        if (_trackDirty) {
          _trackDirty = false;
          await controller.setGeoJsonSource(
            'telemetry-track',
            telemetryTrackGeoJson(widget.trackSegments),
          );
        }
        if (_positionDirty) {
          _positionDirty = false;
          await controller.setGeoJsonSource(
            'telemetry-position',
            telemetryPositionGeoJson(widget.position),
          );
        }
        if (_centerOnResortChange) {
          _centerOnResortChange = false;
          _centerOnFirstFix = false;
          _centerOnFallbackChange = false;
          final center = widget.resortId == null
              ? widget.position
              : widget.fallbackCenter;
          if (center != null) {
            await controller.animateCamera(
              maplibre.CameraUpdate.newLatLngZoom(
                maplibre.LatLng(center.latitude, center.longitude),
                14,
              ),
            );
          }
        }
        if (_centerOnFirstFix) {
          _centerOnFirstFix = false;
          _centerOnFallbackChange = false;
          final position = widget.position;
          if (position != null) {
            await controller.animateCamera(
              maplibre.CameraUpdate.newLatLngZoom(
                maplibre.LatLng(position.latitude, position.longitude),
                15,
              ),
            );
          }
        }
        if (_centerOnFallbackChange) {
          _centerOnFallbackChange = false;
          if (widget.position == null && widget.fallbackCenter != null) {
            final center = widget.fallbackCenter!;
            await controller.animateCamera(
              maplibre.CameraUpdate.newLatLngZoom(
                maplibre.LatLng(center.latitude, center.longitude),
                14,
              ),
            );
          }
        }
      }
    } on Object catch (error, stackTrace) {
      debugPrint('Telemetry map update failed: $error\n$stackTrace');
      if (mounted && generation == _generation) {
        setState(() => _error = 'Could not update the route map.');
      }
    } finally {
      if (generation == _generation) _refreshing = false;
    }
  }

  void _resetMap() {
    _generation++;
    _controller = null;
    _styleReady = false;
    _installing = false;
    _refreshing = false;
    _centerOnFirstFix = false;
    _centerOnFallbackChange = false;
    _centerOnResortChange = false;
    _error = null;
    _startLoadTimer();
  }

  void _retry() => setState(_resetMap);

  @override
  void dispose() {
    _generation++;
    _loadTimer?.cancel();
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final generation = _generation;
    final center = widget.preferResortCenter
        ? widget.fallbackCenter ?? widget.position
        : widget.position ?? widget.fallbackCenter;
    final target = center ?? const LatLng(0, 0);
    return Stack(
      fit: StackFit.expand,
      children: [
        maplibre.MapLibreMap(
          key: ValueKey(generation),
          styleString: skiMapStyleString(widget.mapMode),
          initialCameraPosition: maplibre.CameraPosition(
            target: maplibre.LatLng(target.latitude, target.longitude),
            zoom: center == null ? 4 : 14,
            tilt: widget.is3DEnabled ? 60 : 0,
          ),
          minMaxZoomPreference: const maplibre.MinMaxZoomPreference(4, 23),
          annotationOrder: const [],
          compassEnabled: false,
          logoEnabled: false,
          onMapCreated: (controller) {
            if (generation == _generation) _controller = controller;
          },
          onStyleLoadedCallback: () => unawaited(_installStyle(generation)),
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
