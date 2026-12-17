import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;

import 'map_mode_selector.dart';

maplibre.HillshadeLayerProperties skiMapHillshade(MapMode mode) {
  final light = mode == MapMode.light;
  return maplibre.HillshadeLayerProperties(
    hillshadeIlluminationAnchor: 'map',
    hillshadeIlluminationDirection: 315,
    hillshadeIlluminationAltitude: 48,
    hillshadeExaggeration: light ? 0.4 : 0.14,
    hillshadeShadowColor: light ? '#40586A' : '#25313D',
    hillshadeHighlightColor: light ? '#F5FAFF' : '#D5C9AE',
    hillshadeAccentColor: light ? '#718CA0' : '#8195A7',
    hillshadeMethod: 'igor',
  );
}

maplibre.TerrainProperties? skiMapTerrain(
  MapMode mode, {
  required bool enabled,
  String source = 'terrain-dem',
}) {
  if (!enabled) return null;
  return maplibre.TerrainProperties(
    source: source,
    exaggeration: mode == MapMode.light ? 1.3 : 1.15,
  );
}
