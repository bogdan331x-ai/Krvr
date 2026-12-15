import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/widgets/ski_map_category.dart';
import 'package:flutter_application_ski/widgets/ski_map_category_selector.dart';

void main() {
  test(
    'category matching follows segment difficulty and leaves novice distinct',
    () {
      expect(
        skiMapCategory(isLift: false, difficulty: 'easy'),
        SkiMapCategory.easy,
      );
      expect(
        skiMapCategory(isLift: false, difficulty: 'intermediate'),
        SkiMapCategory.intermediate,
      );
      for (final difficulty in ['advanced', 'expert', 'freeride']) {
        expect(
          skiMapCategory(isLift: false, difficulty: difficulty),
          SkiMapCategory.hard,
        );
      }
      expect(
        skiMapCategory(isLift: true, difficulty: 'easy'),
        SkiMapCategory.lifts,
      );
      expect(skiMapCategory(isLift: false, difficulty: 'novice'), isNull);
      expect(skiMapCategory(isLift: false), isNull);
    },
  );

  test('category opacity dims other lines and restores their normal style', () {
    for (final category in [...SkiMapCategory.values, null]) {
      expect(skiMapCategoryOpacity(category, null), 1);
      for (final selected in SkiMapCategory.values) {
        expect(
          skiMapCategoryOpacity(category, selected),
          category == selected ? 1 : 0.16,
        );
      }
    }
    final expression = skiMapOpacityExpression(SkiMapCategory.lifts, 0.8);
    expect(expression, [
      'case',
      [
        '==',
        ['get', 'category'],
        'lifts',
      ],
      0.8,
      0.8 * 0.16,
    ]);
    expect(const SkiMapLineOpacity(0.94).toJson(skipNulls: false), {
      'line-opacity': 0.94,
    });
    expect(skiMapOpacityExpression(null, 0.94), 0.94);
  });

  testWidgets('dots expand only the active short label and toggle off', (
    tester,
  ) async {
    SkiMapCategory? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Align(
              alignment: Alignment.topLeft,
              child: SkiMapCategorySelector(
                selected: selected,
                onSelected: (category) => setState(() {
                  selected = selected == category ? null : category;
                }),
              ),
            ),
          ),
        ),
      ),
    );
    for (final label in ['Easy', 'Interm.', 'Hard', 'Lifts']) {
      expect(find.text(label), findsNothing);
    }
    for (final (label, category) in [
      ('Easy', SkiMapCategory.easy),
      ('Interm.', SkiMapCategory.intermediate),
      ('Hard', SkiMapCategory.hard),
      ('Lifts', SkiMapCategory.lifts),
    ]) {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
      expect(selected, category);
      for (final other in ['Easy', 'Interm.', 'Hard', 'Lifts']) {
        expect(
          find.text(other),
          other == label ? findsOneWidget : findsNothing,
        );
      }
    }
    await tester.tap(find.byTooltip('Lifts'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('Lifts'), findsNothing);
  });
}
