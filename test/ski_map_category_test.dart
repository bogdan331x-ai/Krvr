import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/widgets/ski_map_category.dart';
import 'package:flutter_application_ski/widgets/ski_map_category_selector.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';

import 'helpers/space_test_fonts.dart';

void main() {
  setUpAll(loadSpaceTestFonts);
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
      for (final difficulty in ['advanced', 'freeride']) {
        expect(
          skiMapCategory(isLift: false, difficulty: difficulty),
          SkiMapCategory.hard,
        );
      }
      expect(
        skiMapCategory(isLift: false, difficulty: 'expert'),
        SkiMapCategory.hard,
      );
      expect(
        skiMapCategory(isLift: true, difficulty: 'easy'),
        SkiMapCategory.lifts,
      );
      expect(skiMapCategory(isLift: false, difficulty: 'novice'), SkiMapCategory.easy);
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

  testWidgets(
    'selector stays compact as categories are highlighted and toggled',
    (tester) async {
      SkiMapCategory? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSpaceTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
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
        ),
      );
      final selector = find.byType(SkiMapCategorySelector);
      final compactSize = tester.getSize(selector);
      expect(compactSize.width, 44);
      for (final label in ['Easy', 'Interm.', 'Hard', 'Lifts']) {
        expect(find.byTooltip(label), findsOneWidget);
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
        expect(tester.getSize(selector), compactSize);
        for (final other in ['Easy', 'Interm.', 'Hard', 'Lifts']) {
          expect(find.text(other), findsNothing);
          final semantics = tester.widget<Semantics>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  widget.properties.label == other &&
                  widget.properties.button == true,
            ),
          );
          expect(semantics.properties.selected, other == label);
          final ink = tester.widget<Ink>(
            find.descendant(
              of: find.byTooltip(other),
              matching: find.byType(Ink),
            ),
          );
          final color = (ink.decoration! as BoxDecoration).color;
          expect(color == Colors.transparent, other != label);
        }
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byTooltip('Lifts'));
      await tester.pumpAndSettle();
      expect(selected, isNull);
      expect(tester.getSize(selector), compactSize);
      for (final label in ['Easy', 'Interm.', 'Hard', 'Lifts']) {
        expect(find.byTooltip(label), findsOneWidget);
      }
    },
  );
}
