import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/widgets/user_location_map.dart';

void main() {
  test('Mapbox location is a centered circle with a screen-aligned label', () {
    const position = LatLng(45.35, 25.55);
    final feature = userLocationFeature(position, ' Rider ');
    expect(feature['properties'], {'kind': 'user', 'label': 'Rider'});
    expect(feature['geometry'], {
      'type': 'Point',
      'coordinates': [25.55, 45.35],
    });

    final circle = userLocationCircleStyle.toJson();
    expect(circle['circle-pitch-alignment'], 'viewport');
    expect(circle['circle-pitch-scale'], 'viewport');
    expect(circle['circle-radius'], 14);
    final label = userLocationLabelStyle.toJson();
    expect(label['text-rotation-alignment'], 'viewport');
    expect(label['text-pitch-alignment'], 'viewport');
    expect(label['text-allow-overlap'], true);
    expect(label['text-ignore-placement'], true);
  });

  testWidgets('fallback circle stays on coordinates and label stays upright', (
    tester,
  ) async {
    const center = LatLng(45.35, 25.55);
    const position = LatLng(45.3501, 25.5502);
    final controller = MapController();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 400,
            height: 400,
            child: FlutterMap(
              mapController: controller,
              options: const MapOptions(initialCenter: center, initialZoom: 14),
              children: [
                MarkerLayer(
                  markers: [userLocationFallbackMarker(position, 'Rider')],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    for (final (bearing, zoom) in [(0.0, 14.0), (65.0, 16.0), (180.0, 13.0)]) {
      controller.move(center, zoom);
      controller.rotate(bearing);
      await tester.pump();
      final expected = controller.camera.latLngToScreenPoint(position);
      final origin = tester.getTopLeft(find.byType(FlutterMap));
      final circle = find.byKey(const ValueKey('user-location-circle'));
      final label = find.byKey(const ValueKey('user-location-label'));
      final actual = tester.getCenter(circle) - origin;
      expect(actual.dx, closeTo(expected.x, 0.1));
      expect(actual.dy, closeTo(expected.y, 0.1));
      expect(
        tester.getTopLeft(label).dy,
        closeTo(tester.getTopRight(label).dy, 0.1),
      );
      expect(tester.getCenter(label).dy, lessThan(tester.getCenter(circle).dy));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
