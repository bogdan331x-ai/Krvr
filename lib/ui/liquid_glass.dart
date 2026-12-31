import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import 'liquid_glass_lens.dart';

enum KrvrLiquidGlassVariant { button, tabBar, pill, sliderThumb, track }

const krvrGlassForeground = Color(0xFFF2F5F9);

/// Slight overshoot used for magnetic snapping.
const krvrGlassSnapCurve = Cubic(0.3, 1.22, 0.45, 1);

/// Clear glass fill: what is behind stays recognisable through it.
const krvrTabBarGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0x381B2635), Color(0x1F202B39), Color(0x2E111925)],
  stops: [0, 0.30, 1],
);

const krvrTabPillGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0x38B9C1CB), Color(0x1F8A96A3), Color(0x24667080)],
);

/// Text and icons on clear glass carry their own contrast.
const krvrTabLabelShadows = [
  Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1)),
  Shadow(color: Color(0x80000000), blurRadius: 8),
];

Duration krvrGlassMotionDuration(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled
    ? Duration.zero
    : duration;

/// Interactive water-drop lens shared by every glass control. It animates only
/// in response to touch, so nothing runs while idle, hidden or backgrounded.
class KrvrLiquidGlassSurface extends StatefulWidget {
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
    this.interactive = true,
    this.light = const Alignment(-0.5, -1),
  }) : assert(blurSigma >= 10 && blurSigma <= 14),
       assert(tintOpacity >= 0 && tintOpacity <= 1);

  /// The tab bar recipe, shared by every control floating over content: one
  /// bounded blur, a faint fill and a rim, with no refraction or resting light.
  const KrvrLiquidGlassSurface.clear({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.padding = EdgeInsets.zero,
    this.pressed = false,
    this.specularTint,
  }) : variant = KrvrLiquidGlassVariant.tabBar,
       blur = true,
       blurSigma = 10,
       backgroundGradient = krvrTabBarGradient,
       highContrast = false,
       tint = null,
       tintOpacity = 0.08,
       interactive = true,
       light = const Alignment(-0.5, -1);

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
  final bool interactive;

  /// Where the specular light rests when the surface is not touched.
  final Alignment light;

  @override
  State<KrvrLiquidGlassSurface> createState() => _KrvrLiquidGlassSurfaceState();
}

class _KrvrLiquidGlassSurfaceState extends State<KrvrLiquidGlassSurface>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _ripple = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  );
  late final KrvrLensMotion _motion = KrvrLensMotion(
    press: _press,
    ripple: _ripple,
  );
  int? _pointer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  bool get _animate =>
      krvrGlassMotionDuration(context, const Duration(seconds: 1)) !=
      Duration.zero;

  void _rest() {
    _pointer = null;
    _press
      ..stop()
      ..value = 0;
    _ripple
      ..stop()
      ..value = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_animate) _rest();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _rest();
  }

  void _touch(Offset position) {
    final size = context.size;
    if (size == null || size.isEmpty) return;
    _motion.touch.value = Offset(
      (position.dx / size.width).clamp(0.0, 1.0),
      (position.dy / size.height).clamp(0.0, 1.0),
    );
  }

  void _down(PointerDownEvent event) {
    if (!widget.interactive || _pointer != null || !_animate) return;
    _pointer = event.pointer;
    _touch(event.localPosition);
    _press.animateTo(1, duration: const Duration(milliseconds: 90));
    _ripple.forward(from: 0);
  }

  void _release(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _press.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 420, damping: 19),
        _press.value,
        0,
        0,
        snapToEnd: true,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _press.dispose();
    _ripple.dispose();
    _motion.touch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final KrvrLiquidGlassSurface(
      :variant,
      :child,
      :borderRadius,
      :padding,
      :blur,
      :blurSigma,
      :highContrast,
      :pressed,
      :tint,
      :tintOpacity,
      :specularTint,
      :backgroundGradient,
    ) = widget;
    final restLight = Offset(
      (widget.light.x + 1) / 2,
      (widget.light.y + 1) / 2,
    );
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
      child: Listener(
        onPointerDown: _down,
        onPointerMove: (event) {
          if (event.pointer == _pointer) _touch(event.localPosition);
        },
        onPointerUp: _release,
        onPointerCancel: _release,
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Stack(
            children: [
              if (useBlur)
                Positioned.fill(
                  child: KrvrLensBackdrop(
                    motion: _motion,
                    borderRadius: borderRadius,
                    blurSigma: blurSigma,
                    refract: variant != KrvrLiquidGlassVariant.tabBar,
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
                            const Color(0xFFB9C1CB)
                                .withValues(alpha: topOpacity),
                          ),
                          const Color(0xFF64707D).withValues(alpha: 0.21),
                          const Color(0xFF414B57).withValues(alpha: 0.23),
                        ],
                        stops: const [0, 0.30, 1],
                      ),
                ),
                child: CustomPaint(
                  painter: KrvrLensCausticPainter(
                    motion: _motion,
                    restLight: restLight,
                    tint: specularTint,
                    restSpots:
                        variant != KrvrLiquidGlassVariant.tabBar &&
                        variant != KrvrLiquidGlassVariant.pill,
                  ),
                  foregroundPainter: KrvrLensRimPainter(
                    motion: _motion,
                    restLight: restLight,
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

class KrvrGlassPressEffect extends StatefulWidget {
  const KrvrGlassPressEffect({
    super.key,
    required this.builder,
    this.enabled = true,
    this.pressedScale = 0.96,
  });

  final Widget Function(BuildContext context, bool pressed) builder;
  final bool enabled;

  /// Below 1 compresses like a drop; above 1 lets the lens swell.
  final double pressedScale;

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
      scale: _pressed && widget.enabled ? widget.pressedScale : 1,
      duration: krvrGlassMotionDuration(
        context,
        Duration(milliseconds: _pressed ? 150 : 380),
      ),
      // Elastic rebound on release.
      curve: _pressed ? Curves.easeOutCubic : const ElasticOutCurve(0.6),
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
    final activation = reduceMotion ? 0.0 : activationAnimation.value;
    // The drop stretches along the track while it is being dragged.
    final rect = Rect.fromCenter(
      center: center,
      width: 21 * (1 + 0.32 * activation),
      height: 21 * (1 + 0.04 * activation),
    );
    context.canvas.drawOval(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE0E5EA), Color(0xFF929EA9), Color(0xFF586470)],
        ).createShader(rect),
    );
    context.canvas.drawOval(
      rect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xCCFFFFFF),
    );
  }
}
