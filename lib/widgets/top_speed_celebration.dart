import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';

Future<void> showTopSpeedCelebration(
  BuildContext context, {
  required double speedKmh,
  required double previousSpeedKmh,
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Dismiss new top speed',
  barrierColor: Colors.black.withValues(alpha: 0.72),
  transitionDuration: const Duration(milliseconds: 450),
  pageBuilder: (context, animation, secondaryAnimation) =>
      _TopSpeedDialog(speedKmh: speedKmh, previousSpeedKmh: previousSpeedKmh),
  transitionBuilder: (context, animation, secondaryAnimation, child) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(curved),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
          child: child,
        ),
      ),
    );
  },
);

class _TopSpeedDialog extends StatefulWidget {
  const _TopSpeedDialog({
    required this.speedKmh,
    required this.previousSpeedKmh,
  });

  final double speedKmh;
  final double previousSpeedKmh;

  @override
  State<_TopSpeedDialog> createState() => _TopSpeedDialogState();
}

class _TopSpeedDialogState extends State<_TopSpeedDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final difference = widget.speedKmh - widget.previousSpeedKmh;
    final differenceLabel = difference < 0.05
        ? '<0.1 km/h'
        : '+${difference.toStringAsFixed(1)} km/h';
    return Dialog(
      backgroundColor: SpacePalette.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) {
                final pulse = MediaQuery.disableAnimationsOf(context)
                    ? 0.0
                    : _pulse.value;
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: SpacePalette.orange.withValues(
                      alpha: 0.10 + pulse * 0.08,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: SpacePalette.orangeLight.withValues(
                          alpha: 0.08 + pulse * 0.12,
                        ),
                        blurRadius: 18 + pulse * 14,
                        spreadRadius: pulse * 3,
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: const Icon(
                Icons.speed,
                color: SpacePalette.orangeLight,
                size: 36,
              ),
            ),
            const SizedBox(height: 24),
            const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'NEW TOP SPEED',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: krvrDisplayFontFamily,
                  color: SpacePalette.orangeLight,
                  fontSize: 18,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '${widget.speedKmh.toStringAsFixed(1)} km/h',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: SpacePalette.text,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              differenceLabel,
              style: const TextStyle(
                color: SpacePalette.orangeLight,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Fear is the mind-killer.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: SpacePalette.muted,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}
