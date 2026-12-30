import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';

class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key, this.above});

  final Widget? above;

  static double bottomOffset(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + 8;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 16,
    right: 16,
    bottom: bottomOffset(context),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (above != null) ...[
          Flexible(child: SingleChildScrollView(reverse: true, child: above)),
          const SizedBox(height: 8),
        ],
        DecoratedBox(
          key: const ValueKey('map-attribution-background'),
          decoration: BoxDecoration(
            color: SpacePalette.background.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '© OpenStreetMap contributors',
                style: TextStyle(color: SpacePalette.text, fontSize: 9),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
