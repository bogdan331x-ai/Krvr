import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;

import 'ski_map_style.dart';

enum SkiMapCategory { easy, intermediate, hard, lifts }

SkiMapCategory? skiMapCategory({required bool isLift, String? difficulty}) {
  if (isLift) return SkiMapCategory.lifts;
  final normalized = difficulty?.trim().toLowerCase();
  if (normalized == null ||
      normalized.isEmpty ||
      normalized == 'unknown' ||
      normalized == 'not reported') {
    return null;
  }
  if (const {'novice', 'beginner', 'easy', 'green', 'b', '1', '1a'}
      .contains(normalized)) {
    return SkiMapCategory.easy;
  }
  if (const {'black', 'expert', 'severe', 'noir', 'xs', 'double black',
      'advanced', 'freeride', 'hard', 'difficult'}
      .contains(normalized)) {
    return SkiMapCategory.hard;
  }
  if (const {'medium', 'intermediate', 'red'}
      .contains(normalized)) {
    return SkiMapCategory.intermediate;
  }
  switch (difficultyWeight(difficulty)) {
    case SkiDifficultyWeight.easy:
      return SkiMapCategory.easy;
    case SkiDifficultyWeight.red:
      return SkiMapCategory.hard;
    case SkiDifficultyWeight.black:
      return SkiMapCategory.hard;
  }
}

double skiMapCategoryOpacity(
  SkiMapCategory? category,
  SkiMapCategory? selected,
) => selected == null || category == selected ? 1 : 0.16;

Object skiMapOpacityExpression(SkiMapCategory? selected, double baseOpacity) =>
    selected == null
    ? baseOpacity
    : [
        'case',
        [
          '==',
          ['get', 'category'],
          selected.name,
        ],
        baseOpacity,
        baseOpacity * 0.16,
      ];

// MapLibre's generated properties serialize unset fields as null on updates.
class SkiMapLineOpacity implements maplibre.LayerProperties {
  const SkiMapLineOpacity(this.opacity);

  final Object opacity;

  @override
  Map<String, dynamic> toJson({bool skipNulls = true}) => {
    'line-opacity': opacity,
  };
}
