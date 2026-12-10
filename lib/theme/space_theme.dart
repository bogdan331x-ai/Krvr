import 'package:material_ui/material_ui.dart';

abstract final class SpacePalette {
  static const background = Color(0xFF070912);
  static const night = Color(0xFF0B0E1A);
  static const surface = Color(0xFF141B2D);
  static const text = Color(0xFFF4F7FF);
  static const muted = Color(0xFFA8B5CB);
  static const blue = Color(0xFF82C5FF);
  static const orange = Color(0xFFFFAD70);
  static const orangeDeep = Color(0xFFF48757);
  static const red = Color(0xFFFF7B82);
  static const border = Color(0x20FFFFFF);
}

class SpaceBackground extends StatelessWidget {
  const SpaceBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF111C38),
              Color(0xFF0B1226),
              SpacePalette.background,
              Color(0xFF160F1A),
            ],
            stops: [0, 0.32, 0.72, 1],
          ),
        ),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.9, -0.85),
            radius: 1.15,
            colors: [Color(0x38416DD1), Color(0x122B4C9A), Color(0x002B4C9A)],
            stops: [0, 0.45, 1],
          ),
        ),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(1, 0.9),
            radius: 0.95,
            colors: [Color(0x2BBD584A), Color(0x106B2945), Color(0x006B2945)],
            stops: [0, 0.42, 1],
          ),
        ),
      ),
      child,
    ],
  );
}
