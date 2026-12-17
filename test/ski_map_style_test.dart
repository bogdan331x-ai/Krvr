import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/widgets/map_mode_selector.dart';
import 'package:flutter_application_ski/widgets/ski_map_art.dart';
import 'package:flutter_application_ski/widgets/ski_map_relief.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';

import 'helpers/space_test_fonts.dart';

void main() {
  setUpAll(loadSpaceTestFonts);
  testWidgets('map artwork renders usable PNG images', (tester) async {
    await tester.runAsync(() async {
      for (final render in [renderForestPattern, renderSkierMarker]) {
        final bytes = await render();
        final image = await decodeImageFromList(bytes);
        final pixels = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(pixels, isNotNull);
        final rgba = pixels!.buffer.asUint8List();
        var hasVisiblePixel = false;
        for (var i = 3; i < rgba.length; i += 4) {
          if (rgba[i] != 0) {
            hasVisiblePixel = true;
            break;
          }
        }
        expect(hasVisiblePixel, isTrue);
        image.dispose();
      }
    });
  });

  testWidgets('map selector switches between Satellite and Light', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var mode = MapMode.satellite;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: MapModeSelector(
              mode: mode,
              onChanged: (value) => setState(() => mode = value),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Test'), findsNothing);
    for (final (label, expected) in [
      ('Light', MapMode.light),
      ('Satellite', MapMode.satellite),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(mode, expected);
      expect(
        tester.widget<MapModeSelector>(find.byType(MapModeSelector)).mode,
        expected,
      );
    }
  });

  test('Light relief is stronger and 2D disables terrain in both styles', () {
    final lightShade = skiMapHillshade(MapMode.light);
    final satelliteShade = skiMapHillshade(MapMode.satellite);
    expect(lightShade.hillshadeExaggeration as num, greaterThan(0.24));
    expect(satelliteShade.hillshadeExaggeration, 0.14);
    expect(lightShade.hillshadeHighlightColor, '#F5FAFF');
    final lightTerrain = skiMapTerrain(MapMode.light, enabled: true)!;
    final satelliteTerrain = skiMapTerrain(MapMode.satellite, enabled: true)!;
    expect(lightTerrain.source, 'terrain-dem');
    expect(lightTerrain.exaggeration as num, greaterThan(1.15));
    expect(lightTerrain.exaggeration as num, lessThanOrEqualTo(1.4));
    expect(satelliteTerrain.exaggeration, 1.15);
    for (final mode in MapMode.values) {
      expect(skiMapTerrain(mode, enabled: false), isNull);
    }
  });
}
