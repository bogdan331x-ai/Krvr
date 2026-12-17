import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';
import 'map_mode_selector.dart';

const skiMapLightStyle = 'https://tiles.openfreemap.org/styles/positron';
const skiMapHardColor = Color(0xFF070912);
const skiPisteGlowWidth = 7.6;
const skiPisteGlowOpacity = 0.22;
const skiPisteOutlineWidth = 5.2;
const skiPisteOutlineOpacity = 0.8;
const skiPisteLineWidth = 3.2;
const skiPisteLineOpacity = 0.94;
const skiMapLiftColor = '#C77626';
const skiMapLiftWidth = 3.0;
const skiMapLiftDash = [2.0, 2.0];

String skiMapStyleString(MapMode mode) {
  if (mode == MapMode.light) return skiMapLightStyle;
  return jsonEncode(<String, Object>{
    'version': 8,
    'glyphs': 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
    'sources': <String, Object>{
      'esri-world-imagery': <String, Object>{
        'type': 'raster',
        'tiles': <String>[
          'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
        ],
        'tileSize': 256,
        'maxzoom': 23,
        'attribution': 'Imagery © Esri, Maxar, Earthstar Geographics, and the GIS User Community',
      },
    },
    'layers': <Map<String, Object>>[
      <String, Object>{
        'id': 'esri-world-imagery-layer',
        'type': 'raster',
        'source': 'esri-world-imagery',
      },
    ],
  });
}

Color skiMapDifficultyColor(String? difficulty) {
  switch (difficulty?.toLowerCase()) {
    case 'novice':
      return const Color(0xFF36A768);
    case 'easy':
      return const Color(0xFF60A5FA);
    case 'intermediate':
      return const Color(0xFFF87171);
    case 'advanced':
    case 'expert':
    case 'freeride':
      return skiMapHardColor;
    default:
      return SpacePalette.blue;
  }
}
