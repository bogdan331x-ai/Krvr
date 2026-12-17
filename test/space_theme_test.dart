import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:flutter_application_ski/widgets/accent_reflection.dart';
import 'package:flutter_application_ski/widgets/home_section_bar.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/space_test_fonts.dart';

void main() {
  setUpAll(loadSpaceTestFonts);

  testWidgets('application theme provides the bundled font to text and buttons', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: Column(
            children: [
              const Text('Mountain conditions'),
              FilledButton(onPressed: () {}, child: const Text('Start')),
            ],
          ),
        ),
      ),
    );
    final style = tester
        .widget<DefaultTextStyle>(
          find.ancestor(
            of: find.text('Mountain conditions'),
            matching: find.byType(DefaultTextStyle),
          ).first,
        )
        .style;
    expect(style.fontFamily, spaceFontFamily);
    expect(style.fontWeight, FontWeight.w600);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    final context = tester.element(find.byType(FilledButton));
    expect(
      button.style?.backgroundColor?.resolve({}) ??
          Theme.of(context).colorScheme.primary,
      SpacePalette.orange,
    );
  });

  testWidgets('home submenu stays compact and selects each section', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final width in [180.0, 240.0, 320.0, 412.0]) {
      for (final scale in [1.0, 2.0]) {
        var selected = 0;
        var callbacks = 0;
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: buildSpaceTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  child: StatefulBuilder(
                    builder: (context, setState) => HomeSectionBar(
                      selectedIndex: selected,
                      onSelected: (index) {
                        callbacks++;
                        setState(() => selected = index);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.getSize(find.byType(HomeSectionBar)).height, 38);
        for (final (index, label) in [
          (0, 'Home'),
          (1, 'Friends'),
          (2, 'Weather'),
          (3, 'Me'),
        ]) {
          await tester.tap(find.text(label));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(selected, index);
          final bar = tester.getRect(find.byType(HomeSectionBar));
          final indicator = tester.getRect(
            find.byKey(const ValueKey('home-section-indicator')),
          );
          expect(indicator.width, closeTo((width - 8) / 4, 0.01));
          expect(
            indicator.center.dx,
            closeTo(bar.left + 4 + (index + 0.5) * (width - 8) / 4, 0.1),
          );
          final node = tester.getSemantics(find.bySemanticsLabel(label));
          expect(node.flagsCollection.isSelected, ui.Tristate.isTrue);
          expect(tester.takeException(), isNull);
        }
        expect(callbacks, 4);
      }
    }
    semantics.dispose();
  });

  testWidgets('home submenu disables interaction when requested', (
    tester,
  ) async {
    var changed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeSectionBar(
            selectedIndex: 0,
            enabled: false,
            onSelected: (_) => changed = true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Friends'), warnIfMissed: false);
    expect(changed, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('space background preserves child interaction', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpaceBackground(
            child: Center(
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'accent reflection follows the selected tab without blocking taps',
    (tester) async {
      var taps = 0;
      Widget buildBar(int selected, Color accent) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: const ValueKey('bar'),
              child: SizedBox(
                width: 320,
                height: 74,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(36),
                  child: ColoredBox(
                    color: SpacePalette.background,
                    child: AccentReflection(
                      selectedIndex: selected,
                      itemCount: 4,
                      accent: accent,
                      horizontalInset: 7,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => taps++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      Future<int> channelAt(int x, int y, int channel) async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('bar')),
        );
        final result = await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            return bytes!.getUint8((y * image.width + x) * 4 + channel);
          } finally {
            image.dispose();
          }
        });
        return result!;
      }

      await tester.pumpWidget(buildBar(0, SpacePalette.blue));
      await tester.pump();
      expect(
        await channelAt(45, 60, 2),
        greaterThan(await channelAt(275, 60, 2)),
      );
      expect(
        await channelAt(45, 1, 2),
        greaterThan(await channelAt(275, 1, 2)),
      );
      await tester.tap(find.byType(AccentReflection));
      expect(taps, 1);

      await tester.pumpWidget(buildBar(3, SpacePalette.red));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        await channelAt(275, 60, 0),
        greaterThan(await channelAt(45, 60, 0)),
      );
      expect(
        await channelAt(275, 1, 0),
        greaterThan(await channelAt(45, 1, 0)),
      );

      await tester.pumpWidget(buildBar(1, SpacePalette.orange));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        await channelAt(122, 60, 1),
        greaterThan(await channelAt(275, 60, 1)),
      );
      expect(
        await channelAt(122, 1, 1),
        greaterThan(await channelAt(275, 1, 1)),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
