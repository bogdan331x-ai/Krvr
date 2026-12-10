import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';

class HomeSectionBar extends StatelessWidget {
  const HomeSectionBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.enabled = true,
  }) : assert(selectedIndex >= 0 && selectedIndex < 4);

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool enabled;

  static const _labels = ['Home', 'Friends', 'Weather', 'Me'];
  static const _icons = [
    Icons.home_outlined,
    Icons.people_outline,
    Icons.cloud_outlined,
    Icons.person_outline,
  ];
  static const _accents = [
    SpacePalette.blue,
    SpacePalette.orange,
    SpacePalette.blue,
    SpacePalette.red,
  ];

  @override
  Widget build(BuildContext context) {
    final accent = _accents[selectedIndex];
    return SizedBox(
      height: 38,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: SpacePalette.night.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedAlign(
                    alignment: Alignment(-1 + 2 * selectedIndex / 3, 0),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: FractionallySizedBox(
                      widthFactor: 0.25,
                      heightFactor: 1,
                      child: AnimatedContainer(
                        key: const ValueKey('home-section-indicator'),
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              accent.withValues(alpha: 0.26),
                              SpacePalette.blue.withValues(alpha: 0.12),
                              SpacePalette.red.withValues(alpha: 0.08),
                              SpacePalette.orange.withValues(alpha: 0.1),
                            ],
                            stops: const [0, 0.38, 0.72, 1],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.26),
                          ),
                        ),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Container(
                            width: 30,
                            height: 1,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  accent.withValues(alpha: 0),
                                  accent.withValues(alpha: 0.38),
                                  accent.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: Row(
                      children: [
                        for (var index = 0; index < _labels.length; index++)
                          Expanded(
                            child: Semantics(
                              button: true,
                              selected: index == selectedIndex,
                              enabled: enabled,
                              label: _labels[index],
                              onTap: enabled ? () => onSelected(index) : null,
                              child: ExcludeSemantics(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: enabled
                                      ? () => onSelected(index)
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              _icons[index],
                                              size: 14,
                                              weight: 400,
                                              color: index == selectedIndex
                                                  ? accent
                                                  : SpacePalette.muted,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              _labels[index],
                                              maxLines: 1,
                                              style: TextStyle(
                                                color: index == selectedIndex
                                                    ? SpacePalette.text
                                                    : SpacePalette.muted,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
