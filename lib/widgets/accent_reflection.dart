import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../ui/liquid_glass.dart';

class AccentReflection extends StatelessWidget {
  const AccentReflection({
    super.key,
    required this.selectedIndex,
    required this.itemCount,
    required this.accent,
    required this.child,
    this.horizontalInset = 0,
  }) : assert(itemCount > 0),
       assert(selectedIndex >= 0 && selectedIndex < itemCount),
       assert(horizontalInset >= 0);

  final int selectedIndex;
  final int itemCount;
  final Color accent;
  final Widget child;
  final double horizontalInset;

  @override
  Widget build(BuildContext context) {
    final position = (selectedIndex + 0.5) / itemCount;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: position, end: position),
      duration: krvrGlassMotionDuration(
        context,
        const Duration(milliseconds: 260),
      ),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, animatedPosition, child) =>
          TweenAnimationBuilder<Color?>(
            tween: ColorTween(begin: accent, end: accent),
            duration: krvrGlassMotionDuration(
              context,
              const Duration(milliseconds: 260),
            ),
            curve: Curves.easeOutCubic,
            child: child,
            builder: (context, animatedAccent, child) => CustomPaint(
              painter: _AccentReflectionPainter(
                position: animatedPosition,
                accent: animatedAccent!,
                horizontalInset: horizontalInset,
              ),
              child: child,
            ),
          ),
    );
  }
}

class _AccentReflectionPainter extends CustomPainter {
  const _AccentReflectionPainter({
    required this.position,
    required this.accent,
    required this.horizontalInset,
  });

  final double position;
  final Color accent;
  final double horizontalInset;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1.2 || size.height <= 1.2) return;
    final inset = horizontalInset.clamp(0.0, size.width / 2);
    final centerX = inset + (size.width - 2 * inset) * position;
    final edgePosition = (centerX / size.width).clamp(0.002, 0.998);
    final center = Offset(centerX, size.height * 0.82);
    final glow = Paint()
      ..shader = ui.Gradient.radial(
        center,
        size.width * 0.33,
        [
          accent.withValues(alpha: 0.20),
          accent.withValues(alpha: 0.06),
          accent.withValues(alpha: 0),
        ],
        [0, 0.5, 1],
      );
    canvas.drawRect(Offset.zero & size, glow);

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, 0),
        [
          accent.withValues(alpha: 0.06),
          accent.withValues(alpha: 0.14),
          accent.withValues(alpha: 0.45),
          accent.withValues(alpha: 0.14),
          accent.withValues(alpha: 0.06),
        ],
        [
          0,
          (edgePosition - 0.22).clamp(0.001, 0.997),
          edgePosition,
          (edgePosition + 0.22).clamp(0.003, 0.999),
          1,
        ],
      );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0.6, 0.6, size.width - 1.2, size.height - 1.2),
        const Radius.circular(35.4),
      ),
      edge,
    );
  }

  @override
  bool shouldRepaint(covariant _AccentReflectionPainter oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.accent != accent ||
      oldDelegate.horizontalInset != horizontalInset;
}
