import 'dart:convert';

import 'package:material_ui/material_ui.dart';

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
const skiMapEasyColor = Color(0xFF60A5FA);
const skiMapRedColor = Color(0xFFF87171);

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
  switch (difficultyWeight(difficulty)) {
    case SkiDifficultyWeight.easy:
      return skiMapEasyColor;
    case SkiDifficultyWeight.red:
      return skiMapRedColor;
    case SkiDifficultyWeight.black:
      return skiMapHardColor;
  }
}

enum SkiDifficultyWeight { easy, red, black }

SkiDifficultyWeight difficultyWeight(String? difficulty) {
  final normalized = difficulty?.trim().toLowerCase().replaceAll('_', ' ');
  if (normalized == null || normalized.isEmpty ||
      normalized == 'unknown' ||
      normalized == 'not reported') {
    return SkiDifficultyWeight.red;
  }
  if (const {'novice', 'beginner', 'easy', 'green', 'b', '1', '1a'}
      .contains(normalized)) {
    return SkiDifficultyWeight.easy;
  }
  if (const {'black', 'expert', 'severe', 'noir', 'xs', 'double black',
      'advanced', 'hard', 'difficult', 'freeride'}
      .contains(normalized)) {
    return SkiDifficultyWeight.black;
  }
  if (const {'medium', 'intermediate', 'red', 'c', '2'}
      .contains(normalized)) {
    return SkiDifficultyWeight.red;
  }
  final numeric = double.tryParse(normalized);
  if (numeric != null) {
    if (numeric <= 1.5) return SkiDifficultyWeight.easy;
    if (numeric <= 2.5) return SkiDifficultyWeight.red;
    return SkiDifficultyWeight.black;
  }
  if (normalized.contains('easy') ||
      normalized.contains('novice') ||
      normalized.contains('beginner')) {
    return SkiDifficultyWeight.easy;
  }
  return SkiDifficultyWeight.red;
}
