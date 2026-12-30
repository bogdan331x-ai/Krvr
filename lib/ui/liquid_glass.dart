import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

enum KrvrLiquidGlassVariant { button, tabBar, pill, sliderThumb, track }

const krvrMapTabBarGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xBD1B2635), Color(0xB8202B39), Color(0xBD111925)],
  stops: [0, 0.30, 1],
);

const krvrMapActiveTabGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xA64D3D31), Color(0xA6423731), Color(0xA6342D29)],
);

Duration krvrGlassMotionDuration(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled
    ? Duration.zero
    : duration;

class KrvrLiquidGlassSurface extends StatelessWidget {
  const KrvrLiquidGlassSurface({
    super.key,
    required this.variant,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.padding = EdgeInsets.zero,
    this.blur = false,
    this.blurSigma = 12,
    this.highContrast = false,
    this.pressed = false,
    this.tint,
    this.tintOpacity = 0.08,
    this.specularTint,
    this.backgroundGradient,
  }) : assert(blurSigma >= 10 && blurSigma <= 14),
       assert(tintOpacity >= 0 && tintOpacity <= 1);

  final KrvrLiquidGlassVariant variant;
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final bool blur;
  final double blurSigma;
  final bool highContrast;
  final bool pressed;
  final Color? tint;
  final double tintOpacity;
  final Color? specularTint;
  final Gradient? backgroundGradient;

  @override
  Widget build(BuildContext context) {
    final inheritedBlur = _GlassBlurScope.maybeOf(context);
    final useBlur = blur && !inheritedBlur;
    final topOpacity = switch (variant) {
      KrvrLiquidGlassVariant.tabBar => 0.30,
      KrvrLiquidGlassVariant.pill => 0.31,
      KrvrLiquidGlassVariant.sliderThumb => 0.32,
      KrvrLiquidGlassVariant.track => 0.18,
      KrvrLiquidGlassVariant.button => 0.27,
    };
    return _GlassBlurScope(
      active: inheritedBlur || useBlur,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          children: [
            if (useBlur)
              Positioned.fill(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: blurSigma,
                    sigmaY: blurSigma,
                  ),
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: highContrast ? const Color(0xC0090D16) : null,
                gradient:
                    backgroundGradient ??
                    LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.alphaBlend(
                          tint?.withValues(alpha: tintOpacity) ??
                              const Color(0x00000000),
                          const Color(0xFFB9C1CB).withValues(alpha: topOpacity),
                        ),
                        const Color(0xFF64707D).withValues(alpha: 0.21),
                        const Color(0xFF414B57).withValues(alpha: 0.23),
                      ],
                      stops: const [0, 0.30, 1],
                    ),
              ),
              child: CustomPaint(
                foregroundPainter: _GlassSpecularPainter(
                  borderRadius: borderRadius,
                  pressed: pressed,
                  tint: specularTint,
                ),
                child: Padding(padding: padding, child: child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassBlurScope extends InheritedWidget {
  const _GlassBlurScope({required this.active, required super.child});

  final bool active;

  static bool maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlassBlurScope>()?.active ??
      false;

  @override
  bool updateShouldNotify(_GlassBlurScope oldWidget) =>
      active != oldWidget.active;
}

class _GlassSpecularPainter extends CustomPainter {
  const _GlassSpecularPainter({
    required this.borderRadius,
    required this.pressed,
    required this.tint,
  });

  final BorderRadius borderRadius;
  final bool pressed;
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) return;
    final rect = Offset.zero & size;
    final border = borderRadius.toRRect(rect.deflate(0.5));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          (tint == null ? Colors.white : Color.lerp(Colors.white, tint, 0.35)!)
              .withValues(alpha: pressed ? 0.65 : 0.40),
          (tint ?? const Color(0xFFCBD3DA)).withValues(
            alpha: pressed ? 0.28 : 0.18,
          ),
          const Color(0xFF9BA5B0).withValues(alpha: 0.06),
        ],
      ).createShader(rect);
    canvas.drawRRect(border, paint);
    final highlight = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: pressed ? 0.32 : 0.18),
          Colors.white.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, 1, size.width, 1));
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.14, 1, size.width * 0.72, 1),
      highlight,
    );
  }

  @override
  bool shouldRepaint(_GlassSpecularPainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      pressed != oldDelegate.pressed ||
      tint != oldDelegate.tint;
}

class KrvrGlassPressEffect extends StatefulWidget {
  const KrvrGlassPressEffect({
    super.key,
    required this.builder,
    this.enabled = true,
  });

  final Widget Function(BuildContext context, bool pressed) builder;
  final bool enabled;

  @override
  State<KrvrGlassPressEffect> createState() => _KrvrGlassPressEffectState();
}

class _KrvrGlassPressEffectState extends State<KrvrGlassPressEffect> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: widget.enabled ? (_) => _setPressed(true) : null,
    onPointerUp: (_) => _setPressed(false),
    onPointerCancel: (_) => _setPressed(false),
    child: AnimatedScale(
      scale: _pressed && widget.enabled ? 0.96 : 1,
      duration: krvrGlassMotionDuration(
        context,
        const Duration(milliseconds: 150),
      ),
      curve: Curves.easeOutCubic,
      child: widget.builder(context, _pressed && widget.enabled),
    ),
  );
}

class KrvrLiquidGlassSlider extends StatelessWidget {
  const KrvrLiquidGlassSlider({
    super.key,
    required this.controller,
    this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.accent = const Color(0xFFFF7A1A),
    this.enabled = true,
    this.semanticFormatterCallback,
  }) : assert(min < max),
       assert(divisions == null || divisions > 0);

  final ValueNotifier<double> controller;
  final ValueChanged<double>? onChanged;
  final double min;
  final double max;
  final int? divisions;
  final Color accent;
  final bool enabled;
  final SemanticFormatterCallback? semanticFormatterCallback;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    return Material(
      type: MaterialType.transparency,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 6,
          trackShape: const _GlassSliderTrack(),
          thumbShape: _GlassSliderThumb(reduceMotion: reduceMotion),
          overlayShape: SliderComponentShape.noOverlay,
          activeTrackColor: accent,
          inactiveTrackColor: const Color(0x665E6A77),
        ),
        child: ValueListenableBuilder<double>(
          valueListenable: controller,
          builder: (context, value, child) => Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            semanticFormatterCallback: semanticFormatterCallback,
            onChanged: enabled
                ? (next) {
                    controller.value = next;
                    onChanged?.call(next);
                  }
                : null,
          ),
        ),
      ),
    );
  }
}

class _GlassSliderTrack extends RoundedRectSliderTrackShape {
  const _GlassSliderTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
    double additionalActiveTrackHeight = 2,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (rect.isEmpty) return;
    final rounded = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    final canvas = context.canvas;
    canvas.drawRRect(
      rounded,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x669EAAB5), Color(0x55404A56)],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipRRect(rounded);
    final active = textDirection == TextDirection.ltr
        ? Rect.fromLTRB(rect.left, rect.top, thumbCenter.dx, rect.bottom)
        : Rect.fromLTRB(thumbCenter.dx, rect.top, rect.right, rect.bottom);
    canvas.drawRect(
      active,
      Paint()
        ..color = (sliderTheme.activeTrackColor ?? const Color(0xFFFF7A1A))
            .withValues(alpha: isEnabled ? 0.65 : 0.25),
    );
    canvas.restore();
    canvas.drawRRect(
      rounded.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x66D5DCE2),
    );
  }
}

class _GlassSliderThumb extends SliderComponentShape {
  const _GlassSliderThumb({required this.reduceMotion});

  final bool reduceMotion;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.fromRadius(12);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final radius =
        10.5 * (1 + (reduceMotion ? 0 : 0.16 * activationAnimation.value));
    final rect = Rect.fromCircle(center: center, radius: radius);
    context.canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE0E5EA), Color(0xFF929EA9), Color(0xFF586470)],
        ).createShader(rect),
    );
    context.canvas.drawCircle(
      center,
      radius - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xCCFFFFFF),
    );
  }
}
