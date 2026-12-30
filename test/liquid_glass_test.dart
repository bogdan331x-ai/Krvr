import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/ui/liquid_glass.dart';

void main() {
  testWidgets('nested glass shares one bounded backdrop blur', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 180,
            height: 60,
            child: KrvrLiquidGlassSurface(
              variant: KrvrLiquidGlassVariant.tabBar,
              blur: true,
              child: KrvrLiquidGlassSurface(
                variant: KrvrLiquidGlassVariant.pill,
                blur: true,
                child: const Text('Glass'),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(
      filter.filter.toString(),
      ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12).toString(),
    );
    expect(tester.getSize(find.byType(ClipRRect).first), const Size(180, 60));
    expect(find.text('Glass'), findsOneWidget);
  });

  testWidgets('high-contrast glass keeps white text legible over snow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ColoredBox(
            color: Colors.white,
            child: SizedBox(
              width: 100,
              height: 60,
              child: KrvrLiquidGlassSurface(
                variant: KrvrLiquidGlassVariant.tabBar,
                highContrast: true,
                borderRadius: BorderRadius.zero,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    final decorated = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(KrvrLiquidGlassSurface),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final decoration = decorated.decoration as BoxDecoration;
    final gradient = decoration.gradient! as LinearGradient;
    final background = Color.alphaBlend(
      gradient.colors.first,
      Color.alphaBlend(decoration.color!, Colors.white),
    );
    expect(
      1.05 / (background.computeLuminance() + 0.05),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('map glass keeps both tab states readable over bright maps', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: KrvrLiquidGlassSurface(
          variant: KrvrLiquidGlassVariant.tabBar,
          blur: true,
          backgroundGradient: krvrMapTabBarGradient,
          child: KrvrLiquidGlassSurface(
            variant: KrvrLiquidGlassVariant.pill,
            backgroundGradient: krvrMapActiveTabGradient,
            child: SizedBox(width: 100, height: 60),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    final surfaces = tester
        .widgetList<KrvrLiquidGlassSurface>(find.byType(KrvrLiquidGlassSurface))
        .toList();
    final bar = surfaces.first.backgroundGradient! as LinearGradient;
    final pill = surfaces.last.backgroundGradient! as LinearGradient;
    const inactive = Color(0xFFE6ECF5);
    for (final mapColor in [Colors.white, const Color(0xFFFFEBA0)]) {
      for (final barColor in bar.colors) {
        final background = Color.alphaBlend(barColor, mapColor);
        final inactiveContrast =
            (inactive.computeLuminance() + 0.05) /
            (background.computeLuminance() + 0.05);
        expect(inactiveContrast, greaterThanOrEqualTo(4.5));
        for (final pillColor in pill.colors) {
          final activeBackground = Color.alphaBlend(pillColor, background);
          final activeContrast =
              1.05 / (activeBackground.computeLuminance() + 0.05);
          expect(activeContrast, greaterThanOrEqualTo(4.5));
        }
      }
    }
  });

  testWidgets('press feedback respects reduced motion and retains taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Center(
          child: KrvrGlassPressEffect(
            builder: (context, pressed) => KrvrLiquidGlassSurface(
              variant: KrvrLiquidGlassVariant.button,
              pressed: pressed,
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('Action'),
              ),
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Action')),
    );
    await tester.pump();
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      0.96,
    );
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).duration,
      Duration.zero,
    );
    expect(
      tester
          .widget<KrvrLiquidGlassSurface>(find.byType(KrvrLiquidGlassSurface))
          .pressed,
      isTrue,
    );
    await gesture.up();
    await tester.pump();
    expect(taps, 1);
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
  });

  testWidgets('slider updates locally and supports disabled state', (
    tester,
  ) async {
    final value = ValueNotifier(0.25);
    addTearDown(value.dispose);
    var shellBuilds = 0;
    var callbacks = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            shellBuilds++;
            return Center(
              child: SizedBox(
                width: 240,
                child: KrvrLiquidGlassSlider(
                  controller: value,
                  onChanged: (_) => callbacks++,
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.drag(find.byType(Slider), const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(value.value, greaterThan(0.25));
    expect(callbacks, greaterThan(0));
    expect(shellBuilds, 1);

    await tester.pumpWidget(
      MaterialApp(
        home: KrvrLiquidGlassSlider(controller: value, enabled: false),
      ),
    );
    final before = value.value;
    await tester.drag(find.byType(Slider), const Offset(-80, 0));
    await tester.pumpAndSettle();
    expect(value.value, before);
  });
}
