import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../ski_map_data.dart';
import 'mapbox_style_support.dart';

class SkiMapSelectableLayer extends StatefulWidget {
  const SkiMapSelectableLayer({
    super.key,
    required this.polylines,
    required this.onTap,
  });

  final List<Polyline<SkiMapFeature>> polylines;
  final ValueChanged<SkiMapFeature?> onTap;

  @override
  State<SkiMapSelectableLayer> createState() => _SkiMapSelectableLayerState();
}

class _SkiMapSelectableLayerState extends State<SkiMapSelectableLayer> {
  final LayerHitNotifier<SkiMapFeature> _hits = ValueNotifier(null);

  @override
  void didUpdateWidget(covariant SkiMapSelectableLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.polylines, widget.polylines)) _hits.value = null;
  }

  @override
  void dispose() {
    _hits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () {
      final values = _hits.value?.hitValues;
      final feature = values == null || values.isEmpty ? null : values.first;
      _hits.value = null;
      widget.onTap(feature);
    },
    child: PolylineLayer<SkiMapFeature>(
      polylines: widget.polylines,
      hitNotifier: _hits,
      minimumHitbox: skiMapTapRadius,
      simplificationTolerance: 0.8,
    ),
  );
}
