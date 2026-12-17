import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/services/resort_index.dart';
import 'package:flutter_application_ski/widgets/favorite_resorts.dart';

void main() {
  const sinaia = Resort(
    id: 'sinaia',
    name: 'Sinaia',
    country: 'Romania',
    position: LatLng(45.35, 25.55),
  );
  const other = Resort(
    id: 'other',
    name: 'Other resort',
    country: 'Austria',
    position: LatLng(47, 10),
  );

  testWidgets('favorites can be added, removed and opened on map or weather', (
    tester,
  ) async {
    final favorites = ValueNotifier<Set<String>>({});
    addTearDown(favorites.dispose);
    Resort? openedMap;
    Resort? openedWeather;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FavoriteResortsButton(
            index: ResortIndex([sinaia, other]),
            currentResort: sinaia,
            favoriteIds: favorites,
            onToggle: (id) {
              final updated = Set<String>.of(favorites.value);
              if (!updated.add(id)) updated.remove(id);
              favorites.value = updated;
            },
            onOpenMap: (resort) => openedMap = resort,
            onOpenWeather: (resort) => openedWeather = resort,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Favorite resorts'));
    await tester.pumpAndSettle();
    expect(find.text('No favorite resorts yet.'), findsOneWidget);
    await tester.tap(find.byTooltip('Add current resort to favorites'));
    await tester.pumpAndSettle();
    expect(favorites.value, {'sinaia'});
    expect(
      find.byTooltip('Remove current resort from favorites'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Weather for Sinaia'));
    await tester.pumpAndSettle();
    expect(openedWeather, same(sinaia));

    await tester.tap(find.byTooltip('Favorite resorts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sinaia').last);
    await tester.pumpAndSettle();
    expect(openedMap, same(sinaia));

    await tester.tap(find.byTooltip('Favorite resorts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Sinaia from favorites'));
    await tester.pumpAndSettle();
    expect(favorites.value, isEmpty);
    expect(find.text('No favorite resorts yet.'), findsOneWidget);
  });

  testWidgets('unavailable favorite can be removed without loading a resort', (
    tester,
  ) async {
    final favorites = ValueNotifier<Set<String>>({'missing'});
    addTearDown(favorites.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FavoriteResortsButton(
            index: ResortIndex([sinaia]),
            currentResort: null,
            favoriteIds: favorites,
            onToggle: (_) => favorites.value = {},
            onOpenMap: (_) => fail('Unavailable resort opened on map'),
            onOpenWeather: (_) => fail('Unavailable resort opened in weather'),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Favorite resorts'));
    await tester.pumpAndSettle();
    expect(find.text('Resort unavailable'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove unavailable resort'));
    await tester.pumpAndSettle();
    expect(favorites.value, isEmpty);
  });

  testWidgets('favorite sheet fits a compact screen with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final favorites = ValueNotifier<Set<String>>({'sinaia', 'other'});
    addTearDown(favorites.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Scaffold(
          body: FavoriteResortsButton(
            index: ResortIndex([sinaia, other]),
            currentResort: sinaia,
            favoriteIds: favorites,
            onToggle: (_) {},
            onOpenMap: (_) {},
            onOpenWeather: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Favorite resorts'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Weather for Sinaia'), findsOneWidget);
  });
}
