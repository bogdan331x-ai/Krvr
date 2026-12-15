import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;

enum SkiMapCategory { easy, intermediate, hard, lifts }

SkiMapCategory? skiMapCategory({required bool isLift, String? difficulty}) {
  if (isLift) return SkiMapCategory.lifts;
  return switch (difficulty?.toLowerCase()) {
    'easy' => SkiMapCategory.easy,
    'intermediate' => SkiMapCategory.intermediate,
    'advanced' || 'expert' || 'freeride' => SkiMapCategory.hard,
    _ => null,
  };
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
