import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/ski_map_data.dart';
import 'package:flutter_application_ski/widgets/ski_map_feature_callout.dart';
import 'package:flutter_application_ski/widgets/ski_map_selectable_layer.dart';

void main() {
  testWidgets(
    'fallback selects thin lines within 30px and clears on blank tap',
    (tester) async {
      const route = SkiMapFeature(
        id: 'route',
        name: 'Run',
        ref: '38',
        pisteRef: null,
        pisteType: 'downhill',
        difficulty: 'easy',
        segmentDifficulties: [],
        aerialway: null,
        status: '',
        isLift: false,
        sector: '',
        segments: [
          [LatLng(0, -0.02), LatLng(0, 0.02)],
        ],
      );
      SkiMapFeature? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                height: 400,
                child: StatefulBuilder(
                  builder: (context, setState) => Stack(
                    children: [
                      FlutterMap(
                        options: MapOptions(
                          initialCenter: const LatLng(0, 0),
                          initialZoom: 13,
                          onTap: (_, _) => setState(() => selected = null),
                        ),
                        children: [
                          SkiMapSelectableLayer(
                            polylines: [
                              Polyline<SkiMapFeature>(
                                points: route.segments.first,
                                strokeWidth: 2,
                                hitValue: route,
                              ),
                            ],
                            onTap: (hit) => setState(() => selected = hit),
                          ),
                        ],
                      ),
                      if (selected != null)
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: SkiMapFeatureCallout(
                            feature: selected!,
                            region: 'Alps',
                            typeLabel: 'Easy',
                            color: Colors.blue,
                            onClose: () => setState(() => selected = null),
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
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(FlutterMap));
      await tester.tapAt(center + const Offset(0, 29));
      await tester.pump();
      expect(selected, same(route));
      expect(find.byType(SkiMapFeatureCallout), findsOneWidget);
      await tester.tapAt(center + const Offset(0, -31));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(selected, isNull);
      expect(find.byType(SkiMapFeatureCallout), findsNothing);
      await tester.tapAt(center + const Offset(0, 25));
      await tester.pump();
      await tester.tap(find.byTooltip('Clear selection'));
      await tester.pump();
      expect(selected, isNull);
    },
  );
}
