import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';

const skiMapLightStyle = 'https://tiles.openfreemap.org/styles/positron';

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
      return SpacePalette.background;
    default:
      return SpacePalette.blue;
  }
}
