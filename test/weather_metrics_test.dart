import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/screens/weather_screen.dart';
import 'package:flutter_application_ski/services/weather_service.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/space_test_fonts.dart';

void main() {
  setUpAll(loadSpaceTestFonts);
  testWidgets('weather screen fits a small screen with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: WeatherScreen(
            name: 'Sinaia',
            location: 'Cota 2000',
            latitude: 45.35,
            longitude: 25.49,
            elevationM: 2000,
            weatherLoader: (latitude, longitude, {elevationM}) async =>
                const WeatherSnapshot(
                  temperature: -12,
                  humidity: 99,
                  windSpeed: 30,
                  windDirection: 45,
                  snowDepth: 0.5,
                  code: 0,
                  pressure: 1015,
                  visibility: 7300,
                  uvIndex: 5,
                  precipitation: 0,
                ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('weather metrics fit the available width at phone sizes', (
    tester,
  ) async {
    const weather = WeatherSnapshot(
      temperature: 1,
      humidity: 99,
      windSpeed: 12345.6,
      windDirection: 45,
      snowDepth: 0.5,
      code: 0,
      pressure: 1015,
      visibility: 7300,
      uvIndex: 5,
      precipitation: 12345.6,
    );

    for (final width in [240.0, 320.0, 360.0, 412.0]) {
      for (final scale in [1.0, 1.6]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSpaceTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Center(
                  child: SizedBox(
                    width: width,
                    child: const WeatherMetrics(weather: weather),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final label in ['UV INDEX', 'WIND', 'VISIBILITY']) {
          final rowFinder = find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Row &&
                  widget.children.length == 3 &&
                  widget.children.first is Expanded &&
                  widget.children.last is Expanded,
            ),
          );
          final row = tester.widget<Row>(rowFinder);
          final left = tester.getRect(find.byWidget(row.children.first));
          final right = tester.getRect(find.byWidget(row.children.last));
          expect(left.width, closeTo((width - 12) / 2, 0.01));
          expect(right.width, closeTo(left.width, 0.01));
          expect(right.left - left.right, closeTo(12, 0.01));
        }
      }
    }
  });
}
