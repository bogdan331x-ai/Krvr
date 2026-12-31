import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../services/resort_index.dart';
import '../theme/space_theme.dart';
import '../ui/liquid_glass.dart';

class FavoriteResortsButton extends StatelessWidget {
  const FavoriteResortsButton({
    super.key,
    required this.index,
    required this.currentResort,
    required this.favoriteIds,
    required this.onToggle,
    required this.onOpenMap,
    required this.onOpenWeather,
    this.enabled = true,
  });

  final ResortIndex? index;
  final Resort? currentResort;
  final ValueListenable<Set<String>> favoriteIds;
  final ValueChanged<String> onToggle;
  final ValueChanged<Resort> onOpenMap;
  final ValueChanged<Resort> onOpenWeather;
  final bool enabled;

  void _open(BuildContext context) {
    final resortIndex = index;
    if (resortIndex == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.72,
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            decoration: BoxDecoration(
              color: SpacePalette.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: SpacePalette.orange.withValues(alpha: 0.65),
              ),
              boxShadow: [
                BoxShadow(
                  color: SpacePalette.orange.withValues(alpha: 0.18),
                  blurRadius: 18,
                ),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: ValueListenableBuilder<Set<String>>(
                valueListenable: favoriteIds,
                builder: (context, ids, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(18, 18, 18, 8),
                      child: Text(
                        'FAVORITE RESORTS',
                        style: TextStyle(
                          color: SpacePalette.orange,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    if (currentResort case final current?)
                      ListTile(
                        title: Text(
                          current.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: const Text('Current resort'),
                        trailing: IconButton(
                          tooltip: ids.contains(current.id)
                              ? 'Remove current resort from favorites'
                              : 'Add current resort to favorites',
                          onPressed: () => onToggle(current.id),
                          icon: Icon(
                            ids.contains(current.id)
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: SpacePalette.orange,
                          ),
                        ),
                      )
                    else
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        child: Text(
                          'Search for a resort to add it to favorites.',
                        ),
                      ),
                    const Divider(),
                    Expanded(
                      child: ids.isEmpty
                          ? const Center(
                              child: Text('No favorite resorts yet.'),
                            )
                          : ListView(
                              children: [
                                for (final id in ids)
                                  if (resortIndex.byId(id) case final resort?)
                                    ListTile(
                                      title: Text(
                                        resort.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        resort.country,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onTap: () {
                                        Navigator.pop(context);
                                        onOpenMap(resort);
                                      },
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip:
                                                'Weather for ${resort.name}',
                                            icon: const Icon(
                                              Icons.wb_sunny_outlined,
                                              color: SpacePalette.orange,
                                            ),
                                            onPressed: () {
                                              Navigator.pop(context);
                                              onOpenWeather(resort);
                                            },
                                          ),
                                          IconButton(
                                            tooltip:
                                                'Remove ${resort.name} from favorites',
                                            icon: const Icon(
                                              Icons.favorite,
                                              color: SpacePalette.orange,
                                            ),
                                            onPressed: () => onToggle(id),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    ListTile(
                                      title: const Text('Resort unavailable'),
                                      trailing: IconButton(
                                        tooltip: 'Remove unavailable resort',
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () => onToggle(id),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<String>>(
    valueListenable: favoriteIds,
    builder: (context, ids, _) => _FavoriteLens(
      resortId: currentResort?.id,
      favorite: currentResort != null && ids.contains(currentResort!.id),
      onPressed: enabled && index != null ? () => _open(context) : null,
    ),
  );
}

class _FavoriteLens extends StatefulWidget {
  const _FavoriteLens({
    required this.resortId,
    required this.favorite,
    required this.onPressed,
  });

  final String? resortId;
  final bool favorite;
  final VoidCallback? onPressed;

  @override
  State<_FavoriteLens> createState() => _FavoriteLensState();
}

class _FavoriteLensState extends State<_FavoriteLens>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );

  @override
  void didUpdateWidget(covariant _FavoriteLens oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Pulse on a toggle only, not when another resort becomes current.
    if (widget.resortId == oldWidget.resortId &&
        widget.favorite != oldWidget.favorite &&
        krvrGlassMotionDuration(context, const Duration(seconds: 1)) !=
            Duration.zero) {
      _pulse.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KrvrGlassPressEffect(
    enabled: widget.onPressed != null,
    builder: (context, pressed) => KrvrLiquidGlassSurface.clear(
      pressed: pressed,
      specularTint: widget.favorite ? SpacePalette.orange : null,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          final wave = math.sin(_pulse.value * math.pi);
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.35 + 0.45 * _pulse.value,
                colors: [
                  SpacePalette.orange.withValues(alpha: 0.38 * wave),
                  SpacePalette.orange.withValues(alpha: 0),
                ],
              ),
            ),
            child: Transform.scale(scale: 1 + 0.22 * wave, child: child),
          );
        },
        child: Material(
          type: MaterialType.transparency,
          child: IconButton(
            tooltip: 'Favorite resorts',
            onPressed: widget.onPressed,
            icon: Icon(
              widget.favorite ? Icons.favorite : Icons.favorite_border,
              color: widget.favorite
                  ? SpacePalette.orange
                  : krvrGlassForeground,
              shadows: krvrTabLabelShadows,
            ),
          ),
        ),
      ),
    ),
  );
}
