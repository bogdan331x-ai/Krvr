import 'package:material_ui/material_ui.dart';

abstract final class SpacePalette {
  static const background = Color(0xFF090D16);
  static const night = Color(0xFF0B101B);
  static const surface = Color(0xFF111827);
  static const text = Color(0xFFF8FAFC);
  static const muted = Color(0xFFA8B5CB);
  static const blue = Color(0xFF82C5FF);
  static const orange = Color(0xFFFF7A1A);
  static const orangeLight = Color(0xFFFFA34D);
  static const orangeDeep = Color(0xFFD94800);
  static const red = Color(0xFFFF7B82);
  static const border = Color(0x20FFFFFF);
}

const spaceFontFamily = 'PlusJakartaSans';

ThemeData buildSpaceTheme() {
  final base = ThemeData.dark();
  final text = base.textTheme.apply(
    fontFamily: spaceFontFamily,
    bodyColor: SpacePalette.text,
    displayColor: SpacePalette.text,
  );
  final typography = text.copyWith(
    displayLarge: text.displayLarge?.copyWith(fontWeight: FontWeight.w700),
    displayMedium: text.displayMedium?.copyWith(fontWeight: FontWeight.w700),
    displaySmall: text.displaySmall?.copyWith(fontWeight: FontWeight.w700),
    headlineLarge: text.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
    headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
    headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
    titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    bodyLarge: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
    bodyMedium: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
    bodySmall: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    labelMedium: text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
    labelSmall: text.labelSmall?.copyWith(fontWeight: FontWeight.w700),
  );
  return base.copyWith(
    scaffoldBackgroundColor: SpacePalette.background,
    textTheme: typography,
    primaryTextTheme: typography,
    iconTheme: const IconThemeData(size: 20, weight: 400),
    primaryIconTheme: const IconThemeData(size: 20, weight: 400),
    cardTheme: CardThemeData(
      color: SpacePalette.surface.withValues(alpha: 0.72),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: SpacePalette.border),
      ),
    ),
    colorScheme: const ColorScheme.dark(
      primary: SpacePalette.orange,
      onPrimary: SpacePalette.background,
      secondary: SpacePalette.orangeLight,
      onSecondary: SpacePalette.background,
      surface: SpacePalette.surface,
      onSurface: SpacePalette.text,
      error: SpacePalette.red,
    ),
  );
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
