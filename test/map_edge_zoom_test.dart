import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/widgets/map_edge_zoom.dart';

void main() {
  test('zoom deltas respect both map engines limits', () {
    expect(mapZoomAfterDelta(4.1, -1, maxZoom: 17.5), 4);
    expect(mapZoomAfterDelta(17.4, 1, maxZoom: 17.5), 17.5);
    expect(mapZoomAfterDelta(22.9, 1, maxZoom: 23), 23);
    expect(mapZoomAfterDelta(12, 0.25, maxZoom: 23), 12.25);
  });

  testWidgets('edge drag zooms while a central drag reaches the map', (
    tester,
  ) async {
    final zooms = <double>[];
    var pans = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 300,
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onVerticalDragUpdate: (_) => pans++,
                    behavior: HitTestBehavior.opaque,
                  ),
                ),
                Positioned.fill(child: MapEdgeZoom(onZoom: zooms.add)),
              ],
            ),
          ),
        ),
      ),
    );
    final origin = tester.getTopLeft(find.byType(MapEdgeZoom));
    await tester.dragFrom(
      origin + const Offset(150, 150),
      const Offset(0, -80),
    );
    expect(pans, greaterThan(0));
    expect(zooms, isEmpty);

    await tester.dragFrom(origin + const Offset(8, 150), const Offset(0, -80));
    expect(zooms, isNotEmpty);
    expect(zooms.first, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('all four edges support drag zoom in both directions', (
    tester,
  ) async {
    final zooms = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 300,
            child: MapEdgeZoom(onZoom: zooms.add),
          ),
        ),
      ),
    );
    final origin = tester.getTopLeft(find.byType(MapEdgeZoom));
    for (final (start, delta) in [
      (const Offset(8, 150), const Offset(0, -80)),
      (const Offset(292, 150), const Offset(0, 80)),
      (const Offset(150, 8), const Offset(80, 0)),
      (const Offset(150, 292), const Offset(-80, 0)),
    ]) {
      zooms.clear();
      await tester.dragFrom(origin + start, delta);
      expect(zooms, isNotEmpty);
      expect(zooms.first.sign, delta.dx == 0 ? -delta.dy.sign : delta.dx.sign);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('edge wheel events are throttled and retain the trailing delta', (
    tester,
  ) async {
    final zooms = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 300,
            child: MapEdgeZoom(onZoom: zooms.add),
          ),
        ),
      ),
    );
    final point =
        tester.getTopLeft(find.byType(MapEdgeZoom)) + const Offset(8, 150);
    for (var i = 0; i < 3; i++) {
      tester.binding.handlePointerEvent(
        PointerScrollEvent(position: point, scrollDelta: const Offset(0, 30)),
      );
    }
    expect(zooms, hasLength(1));
    expect(zooms.first, lessThan(0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(zooms, hasLength(2));
    expect(zooms.last, closeTo(-0.4, 0.0001));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
