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
                slotFraction: 1 / itemCount,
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
    required this.slotFraction,
    required this.accent,
    required this.horizontalInset,
  });

  final double position;
  final double slotFraction;
  final Color accent;
  final double horizontalInset;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1.2 || size.height <= 1.2) return;
    final inset = horizontalInset.clamp(0.0, size.width / 2);
    final slot = (size.width - 2 * inset) * slotFraction;
    final centerX = inset + (size.width - 2 * inset) * position;
    // A soft oval that fades out inside the selected capsule, never reaching
    // the rounded ends of the bar.
    final halfWidth = slot / 2 - 4;
    final halfHeight = size.height / 2 - 6;
    if (halfWidth > 0 && halfHeight > 0) {
      canvas.save();
      canvas.translate(centerX, size.height / 2);
      canvas.scale(halfWidth, halfHeight);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            1,
            [
              accent.withValues(alpha: 0.16),
              accent.withValues(alpha: 0.10),
              accent.withValues(alpha: 0),
            ],
            [0, 0.5, 1],
          ),
      );
      canvas.restore();
    }

    // The edge reflection stays on the straight runs, clear of the corners.
    final corner = (35.4 / size.width).clamp(0.0, 0.49);
    final peak = (centerX / size.width).clamp(corner + 0.002, 0.998 - corner);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, 0),
        [
          accent.withValues(alpha: 0),
          accent.withValues(alpha: 0),
          accent.withValues(alpha: 0.32),
          accent.withValues(alpha: 0),
          accent.withValues(alpha: 0),
        ],
        [
          0,
          (peak - 0.16).clamp(corner, peak),
          peak,
          (peak + 0.16).clamp(peak, 1 - corner),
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
      oldDelegate.slotFraction != slotFraction ||
      oldDelegate.accent != accent ||
      oldDelegate.horizontalInset != horizontalInset;
}
