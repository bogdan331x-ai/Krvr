import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';

enum MapMode { satellite, light }

class MapModeSelector extends StatelessWidget {
  const MapModeSelector({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final MapMode mode;
  final ValueChanged<MapMode> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<MapMode>(
    segments: const [
      ButtonSegment(value: MapMode.satellite, label: Text('Satellite')),
      ButtonSegment(value: MapMode.light, label: Text('Light')),
    ],
    selected: {mode},
    showSelectedIcon: false,
    onSelectionChanged: (selection) => onChanged(selection.single),
    style: ButtonStyle(
      visualDensity: VisualDensity.compact,
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      textStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? SpacePalette.orange
            : const Color(0xE61A1E27),
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Color(0xFF090B0F)
            : const Color(0xFFF6F8FB),
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? SpacePalette.orange
              : Colors.white.withValues(alpha: 0.14),
        ),
      ),
    ),
  );
}
