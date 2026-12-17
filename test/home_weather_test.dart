import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/screens/weather_screen.dart';
import 'package:flutter_application_ski/services/resort_index.dart';
import 'package:flutter_application_ski/services/weather_service.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:flutter_application_ski/widgets/home_weather_card.dart';

import 'helpers/space_test_fonts.dart';

const _first = Resort(
  id: 'first',
  name: 'Sölden',
  country: 'Austria',
  position: LatLng(46.97, 11.01),
);
const _second = Resort(
  id: 'second',
  name: 'Sinaia',
  country: 'Romania',
  position: LatLng(45.35, 25.49),
);
const _forecast = WeatherSnapshot(
  temperature: -8,
  humidity: 80,
  windSpeed: 10,
  snowDepth: 0.53,
  code: 71,
);

void main() {
  setUpAll(loadSpaceTestFonts);

  testWidgets('Weather search can add, replace and remove a Home resort', (
    tester,
  ) async {
    final requests = <LatLng>[];
    final forecasts = <Future<WeatherSnapshot>>[];
    final selected = <String>[];
    Resort? initial;
    String? pinnedId;
    Future<WeatherSnapshot>? pinnedWeather;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return WeatherScreen(
                name: 'Default',
                location: 'Default',
                latitude: 0,
                longitude: 0,
                elevationM: null,
                resortIndex: ResortIndex([_first, _second]),
                initialResort: initial,
                homeResortId: pinnedId,
                onResortSelected: (resort) {
                  selected.add(resort.id);
                  update(() => initial = resort);
                },
                onToggleHome: (resort, future) => update(() {
                  pinnedId = pinnedId == resort.id ? null : resort.id;
                  pinnedWeather = future;
                }),
                weatherLoader: (latitude, longitude, {elevationM}) {
                  requests.add(LatLng(latitude, longitude));
                  final future = Completer<WeatherSnapshot>().future;
                  forecasts.add(future);
                  return future;
                },
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('Add to Home'), findsNothing);
    await tester.tap(find.text('Search resort or country'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'solden');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Sölden'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(selected, ['first']);
    expect(requests, [const LatLng(0, 0), _first.position]);
    await tester.tap(find.text('Add to Home'));
    await tester.pump();
    expect(pinnedId, 'first');
    expect(pinnedWeather, same(forecasts.last));
    expect(find.text('Remove from Home'), findsOneWidget);

    await tester.tap(find.text('Search resort or country'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'sinaia');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Sinaia'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(requests, [const LatLng(0, 0), _first.position, _second.position]);
    await tester.tap(find.text('Replace Home location'));
    await tester.pump();
    expect(pinnedId, 'second');
    await tester.tap(find.text('Remove from Home'));
    await tester.pump();
    expect(pinnedId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved weather card shows snow and opens the selected forecast', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final requests = <LatLng>[];
    var showWeather = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => showWeather
                ? WeatherScreen(
                    name: 'Default',
                    location: 'Default',
                    latitude: 0,
                    longitude: 0,
                    elevationM: null,
                    initialResort: _first,
                    weatherLoader: (latitude, longitude, {elevationM}) {
                      requests.add(LatLng(latitude, longitude));
                      return Completer<WeatherSnapshot>().future;
                    },
                  )
                : Center(
                    child: HomeWeatherCard(
                      resort: _first,
                      weather: Future.value(_forecast),
                      onOpen: () => setState(() => showWeather = true),
                      onRetry: () {},
                    ),
                  ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Sölden'), findsOneWidget);
    expect(find.text('Snow'), findsOneWidget);
    expect(find.text('53 cm snow'), findsOneWidget);
    expect(find.text('-8°'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Sölden'));
    await tester.pump();
    expect(requests, [_first.position]);
    expect(find.byType(WeatherScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saved card reports failures and retries without losing navigation',
    (tester) async {
      var retries = 0;
      var opened = false;
      final request = Completer<WeatherSnapshot>();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSpaceTheme(),
          home: Scaffold(
            body: HomeWeatherCard(
              resort: _first,
              weather: request.future,
              onOpen: () => opened = true,
              onRetry: () => retries++,
            ),
          ),
        ),
      );
      request.completeError(StateError('offline'));
      await tester.pump();
      expect(find.text('Weather unavailable'), findsOneWidget);
      await tester.tap(find.byTooltip('Retry saved weather'));
      expect(retries, 1);
      await tester.tap(find.text('Sölden'));
      expect(opened, isTrue);
    },
  );

  testWidgets('changing selected resort reloads weather only when it changes', (
    tester,
  ) async {
    final requests = <LatLng>[];
    var current = _first;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return WeatherScreen(
                name: 'Default',
                location: 'Default',
                latitude: 0,
                longitude: 0,
                elevationM: null,
                initialResort: current,
                weatherLoader: (latitude, longitude, {elevationM}) {
                  requests.add(LatLng(latitude, longitude));
                  return Completer<WeatherSnapshot>().future;
                },
              );
            },
          ),
        ),
      ),
    );
    expect(requests, [_first.position]);
    update(() => current = _second);
    await tester.pump();
    expect(requests, [_first.position, _second.position]);
    update(() {});
    await tester.pump();
    expect(requests, [_first.position, _second.position]);
  });

  testWidgets('replacing a saved resort does not show the old forecast', (
    tester,
  ) async {
    var resort = _first;
    Future<WeatherSnapshot> weather = Future.value(_forecast);
    final pending = Completer<WeatherSnapshot>();
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return HomeWeatherCard(
                resort: resort,
                weather: weather,
                onOpen: () {},
                onRetry: () {},
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('-8°'), findsOneWidget);
    update(() {
      resort = _second;
      weather = pending.future;
    });
    await tester.pump();
    expect(find.text('Sinaia'), findsOneWidget);
    expect(find.text('-8°'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('pin action fits on a small screen with enlarged text', (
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
            name: 'Default',
            location: 'Default',
            latitude: 0,
            longitude: 0,
            elevationM: null,
            initialResort: _second,
            homeResortId: _first.id,
            onToggleHome: (_, _) {},
            weatherLoader: (latitude, longitude, {elevationM}) =>
                Completer<WeatherSnapshot>().future,
          ),
        ),
      ),
    );
    expect(find.text('Replace Home location'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
