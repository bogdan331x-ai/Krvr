import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

const krvrLensShaderAsset = 'shaders/liquid_glass_lens.frag';

/// Interaction state of one water-drop lens, read at paint time only.
class KrvrLensMotion {
  KrvrLensMotion({required this.press, required this.ripple})
    : touch = ValueNotifier(const Offset(0.5, 0)) {
    repaint = Listenable.merge([press, ripple, touch]);
  }

  /// 0 at rest, 1 while pressed; a release spring may briefly overshoot.
  final Animation<double> press;
  final Animation<double> ripple;

  /// Last touched point as a fraction of the surface size.
  final ValueNotifier<Offset> touch;
  late final Listenable repaint;

  Offset lightAt(Offset rest) =>
      Offset.lerp(rest, touch.value, press.value.clamp(0.0, 1.0))!;
}

/// The single backdrop layer of a glass surface: the refraction shader where
/// Impeller supports it, otherwise a Gaussian blur bounded to the surface.
class KrvrLensBackdrop extends StatefulWidget {
  const KrvrLensBackdrop({
    super.key,
    required this.motion,
    required this.borderRadius,
    required this.blurSigma,
    this.refract = true,
  });

  final KrvrLensMotion motion;
  final BorderRadius borderRadius;
  final double blurSigma;

  /// Off for large capsules, where the sampled frost would look grainy.
  final bool refract;

  @override
  State<KrvrLensBackdrop> createState() => _KrvrLensBackdropState();
}

class _KrvrLensBackdropState extends State<KrvrLensBackdrop> {
  static Future<ui.FragmentProgram?>? _loading;
  static ui.FragmentProgram? _program;

  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    if (!widget.refract || !ui.ImageFilter.isShaderFilterSupported) return;
    if (_program case final program?) {
      _shader = program.fragmentShader();
      return;
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    final program = await (_loading ??=
        ui.FragmentProgram.fromAsset(krvrLensShaderAsset)
            .then<ui.FragmentProgram?>((value) => value)
            .catchError((Object error) {
              debugPrint('Liquid glass shader unavailable: $error');
              return null;
            }));
    _program = program;
    if (mounted && program != null) {
      setState(() => _shader = program.fragmentShader());
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = widget.refract ? _shader : null;
    if (shader == null) {
      return BackdropFilter(
        filterConfig: ImageFilterConfig.blur(
          sigmaX: widget.blurSigma,
          sigmaY: widget.blurSigma,
          tileMode: TileMode.clamp,
          bounded: true,
        ),
        child: const ColoredBox(color: Color(0x00000000)),
      );
    }
    return _ShaderBackdrop(
      shader: shader,
      motion: widget.motion,
      radius: widget.borderRadius.topLeft.x,
      blurSigma: widget.blurSigma,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
  }
}

class _ShaderBackdrop extends LeafRenderObjectWidget {
  const _ShaderBackdrop({
    required this.shader,
    required this.motion,
    required this.radius,
    required this.blurSigma,
    required this.devicePixelRatio,
  });

  final ui.FragmentShader shader;
  final KrvrLensMotion motion;
  final double radius;
  final double blurSigma;
  final double devicePixelRatio;

  @override
  _RenderShaderBackdrop createRenderObject(BuildContext context) =>
      _RenderShaderBackdrop(this);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderShaderBackdrop renderObject,
  ) => renderObject.config = this;
}

class _RenderShaderBackdrop extends RenderBox {
  _RenderShaderBackdrop(this._config);

  _ShaderBackdrop _config;

  set config(_ShaderBackdrop value) {
    if (attached && value.motion != _config.motion) {
      _config.motion.repaint.removeListener(markNeedsPaint);
      value.motion.repaint.addListener(markNeedsPaint);
    }
    _config = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _config.motion.repaint.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _config.motion.repaint.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final dpr = _config.devicePixelRatio;
    final rect = MatrixUtils.transformRect(
      getTransformTo(null),
      Offset.zero & size,
    );
    final motion = _config.motion;
    final values = [
      rect.left * dpr,
      rect.top * dpr,
      rect.width * dpr,
      rect.height * dpr,
      _config.radius * dpr,
      motion.touch.value.dx,
      motion.touch.value.dy,
      motion.ripple.value,
      _config.blurSigma * 0.5 * dpr,
      7 * dpr,
    ];
    // Indices 0 and 1 are the texture size supplied by the engine.
    for (var i = 0; i < values.length; i++) {
      _config.shader.setFloat(i + 2, values[i]);
    }
    final backdrop = (layer as BackdropFilterLayer?) ?? BackdropFilterLayer();
    backdrop.filter = ui.ImageFilter.shader(
      _config.shader,
      filterQuality: FilterQuality.low,
    );
    layer = backdrop;
    // Like BackdropFilter, give the layer bounds with a transparent child.
    context.pushLayer(backdrop, (layerContext, layerOffset) {
      layerContext.canvas.drawRect(
        layerOffset & size,
        Paint()..color = const Color(0x00000000),
      );
    }, offset);
  }
}

/// Caustic light and ripple, painted beneath the surface content.
class KrvrLensCausticPainter extends CustomPainter {
  KrvrLensCausticPainter({
    required this.motion,
    required this.restLight,
    this.tint,
    this.restSpots = true,
  }) : super(repaint: motion.repaint);

  final KrvrLensMotion motion;
  final Offset restLight;
  final Color? tint;
  final bool restSpots;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) return;
    final light = motion.lightAt(restLight);
    final press = motion.press.value.clamp(0.0, 1.0);
    final reach = size.shortestSide * 1.1;

    void spot(Offset fraction, Color color, double alpha) {
      final center = fraction.scale(size.width, size.height);
      canvas.drawCircle(
        center,
        reach,
        Paint()
          ..shader = ui.Gradient.radial(center, reach, [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ]),
      );
    }

    // Large capsules and their indicator stay free of resting light spots.
    final rest = restSpots ? 1.0 : 0.0;
    spot(light, Colors.white, 0.07 * rest + 0.13 * press);
    spot(
      Offset(1 - light.dx, 1 - light.dy),
      tint ?? const Color(0xFFCFE4FF),
      0.05 * rest + 0.05 * press,
    );

    final ripple = motion.ripple.value;
    if (ripple > 0 && ripple < 1) {
      canvas.drawCircle(
        motion.touch.value.scale(size.width, size.height),
        4 + ripple * size.longestSide,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 + 5 * (1 - ripple)
          ..color = (tint ?? Colors.white).withValues(
            alpha: 0.22 * (1 - ripple),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(KrvrLensCausticPainter oldDelegate) =>
      motion != oldDelegate.motion ||
      restLight != oldDelegate.restLight ||
      tint != oldDelegate.tint ||
      restSpots != oldDelegate.restSpots;
}

/// Specular contour and inner micro-rim, oriented toward the light.
class KrvrLensRimPainter extends CustomPainter {
  KrvrLensRimPainter({
    required this.motion,
    required this.restLight,
    required this.borderRadius,
    required this.pressed,
    this.tint,
  }) : super(repaint: motion.repaint);

  final KrvrLensMotion motion;
  final Offset restLight;
  final BorderRadius borderRadius;
  final bool pressed;
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 4 || size.height <= 4) return;
    final rect = Offset.zero & size;
    final light = motion.lightAt(restLight);
    var toLight = Alignment(light.dx * 2 - 1, light.dy * 2 - 1);
    if (toLight.x.abs() < 0.05 && toLight.y.abs() < 0.05) {
      toLight = Alignment.topLeft;
    }
    final highlight = tint == null
        ? Colors.white
        : Color.lerp(Colors.white, tint, 0.35)!;

    canvas.drawRRect(
      borderRadius.toRRect(rect).deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: toLight,
          end: -toLight,
          colors: [
            highlight.withValues(alpha: pressed ? 0.72 : 0.52),
            (tint ?? const Color(0xFFCBD3DA)).withValues(
              alpha: pressed ? 0.24 : 0.14,
            ),
            highlight.withValues(alpha: pressed ? 0.34 : 0.24),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
    canvas.drawRRect(
      borderRadius.toRRect(rect).deflate(2.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..shader = LinearGradient(
          begin: -toLight,
          end: toLight,
          colors: [
            Colors.white.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.08),
          ],
        ).createShader(rect),
    );
    final glint = Rect.fromCenter(
      center: Offset(size.width * (0.25 + light.dx * 0.5), 1.5),
      width: size.width * 0.5,
      height: 1,
    );
    canvas.drawRect(
      glint,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: pressed ? 0.34 : 0.20),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(glint),
    );
  }

  @override
  bool shouldRepaint(KrvrLensRimPainter oldDelegate) =>
      motion != oldDelegate.motion ||
      restLight != oldDelegate.restLight ||
      borderRadius != oldDelegate.borderRadius ||
      pressed != oldDelegate.pressed ||
      tint != oldDelegate.tint;
}
