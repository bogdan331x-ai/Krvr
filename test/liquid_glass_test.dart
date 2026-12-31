import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/ui/liquid_glass.dart';
import 'package:flutter_application_ski/ui/liquid_glass_lens.dart';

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
      filter.filterConfig,
      const ImageFilterConfig.blur(sigmaX: 12, sigmaY: 12, bounded: true),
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

  testWidgets('tab bar glass lets the content behind show through', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RepaintBoundary(
          key: ValueKey('scene'),
          child: ColoredBox(
            color: Color(0xFF00FF00),
            child: Center(
              child: KrvrLiquidGlassSurface(
                variant: KrvrLiquidGlassVariant.tabBar,
                blur: true,
                blurSigma: 10,
                backgroundGradient: krvrTabBarGradient,
                child: SizedBox(width: 200, height: 74),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final scene = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('scene')),
      );
      final image = await scene.toImage();
      final pixels = (await image.toByteData())!;
      final center = (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
      // Most of the green behind the bar still comes through.
      expect(pixels.getUint8(center + 1), greaterThan(180));
      image.dispose();
    });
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

  testWidgets('lens shader compiles with the expected uniform layout', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(krvrLensShaderAsset);
      final shader = program.fragmentShader();
      // Two engine-provided size floats followed by ten set by the lens.
      shader.setFloat(11, 1);
      expect(() => shader.setFloat(12, 1), throwsA(anything));
      shader.dispose();
    });
  });

  testWidgets('lens light follows the finger and rests when idle', (
    tester,
  ) async {
    Widget app({bool disableAnimations = false}) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: const Center(
        child: KrvrLiquidGlassSurface(
          variant: KrvrLiquidGlassVariant.button,
          child: SizedBox(width: 200, height: 100),
        ),
      ),
    );
    KrvrLensMotion motion() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<KrvrLensCausticPainter>()
        .single
        .motion;

    await tester.pumpWidget(app());
    final surface = find.byType(KrvrLiquidGlassSurface);
    final gesture = await tester.startGesture(tester.getCenter(surface));
    await gesture.moveTo(tester.getBottomRight(surface) - const Offset(20, 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(motion().press.value, closeTo(1, 0.01));
    expect(motion().touch.value.dx, closeTo(0.9, 0.01));
    expect(motion().touch.value.dy, closeTo(0.9, 0.01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(motion().press.value, closeTo(0, 0.01));

    final held = await tester.startGesture(tester.getCenter(surface));
    await tester.pump(const Duration(milliseconds: 50));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(motion().press.value, 0);
    expect(motion().ripple.value, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await held.up();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    await tester.pumpWidget(app(disableAnimations: true));
    final still = await tester.startGesture(tester.getCenter(surface));
    await tester.pump(const Duration(milliseconds: 120));
    expect(motion().press.value, 0);
    expect(motion().ripple.value, 0);
    await still.up();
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
