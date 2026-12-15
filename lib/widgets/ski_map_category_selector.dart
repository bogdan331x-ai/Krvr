import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';
import 'ski_map_category.dart';

class SkiMapCategorySelector extends StatelessWidget {
  const SkiMapCategorySelector({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final SkiMapCategory? selected;
  final ValueChanged<SkiMapCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    const labels = {
      SkiMapCategory.easy: 'Easy',
      SkiMapCategory.intermediate: 'Interm.',
      SkiMapCategory.hard: 'Hard',
      SkiMapCategory.lifts: 'Lifts',
    };
    const colors = {
      SkiMapCategory.easy: Color(0xFF60A5FA),
      SkiMapCategory.intermediate: Color(0xFFF87171),
      SkiMapCategory.hard: SpacePalette.background,
      SkiMapCategory.lifts: SpacePalette.orange,
    };
    return Material(
      color: const Color(0xE6101629),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 150),
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final category in SkiMapCategory.values)
              Tooltip(
                message: labels[category]!,
                child: Semantics(
                  button: true,
                  selected: selected == category,
                  label: labels[category],
                  child: InkWell(
                    onTap: () => onSelected(category),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 44,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 44,
                            child: Center(
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: colors[category],
                                  border: Border.all(
                                    color: Colors.white,
                                    width: selected == category ? 2 : 1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (selected == category)
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Text(
                                labels[category]!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
