import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/widgets/map_attribution.dart';
import 'package:flutter_application_ski/widgets/scroll_edge_fade.dart';

void main() {
  testWidgets('map attribution clears the navigation bar and map cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    for (final safeBottom in [0.0, 24.0, 48.0]) {
      tester.view.padding = FakeViewPadding(bottom: safeBottom);
      tester.view.viewPadding = FakeViewPadding(bottom: safeBottom);
      for (final scale in [1.0, 2.0]) {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              extendBody: true,
              bottomNavigationBar: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 7),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Container(
                    key: const ValueKey('navigation'),
                    height: 74,
                  ),
                ),
              ),
              body: const Stack(
                children: [
                  MapAttribution(
                    above: SizedBox(
                      key: ValueKey('map-card'),
                      width: 100,
                      height: 40,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        final nav = tester.getRect(find.byKey(const ValueKey('navigation')));
        final attribution = tester.getRect(
          find.byKey(const ValueKey('map-attribution-background')),
        );
        final card = tester.getRect(find.byKey(const ValueKey('map-card')));
        expect(attribution.bottom, lessThanOrEqualTo(nav.top - 8));
        expect(card.bottom, lessThanOrEqualTo(attribution.top));
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('map cards are not masked away from the map behind them', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        scrollBehavior: EdgeFadeScrollBehavior(),
        home: Scaffold(
          body: Stack(
            children: [
              MapAttribution(
                above: SizedBox(
                  key: ValueKey('map-card'),
                  width: 100,
                  height: 40,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // A ShaderMask ancestor would leave a card's BackdropFilter nothing to blur.
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('map-card')),
        matching: find.byType(ShaderMask),
      ),
      findsNothing,
    );
  });

  testWidgets('tall map cards leave attribution visible on small screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          extendBody: true,
          bottomNavigationBar: SizedBox(
            key: ValueKey('navigation'),
            height: 90,
          ),
          body: Stack(
            children: [
              MapAttribution(above: SizedBox(width: 100, height: 1000)),
            ],
          ),
        ),
      ),
    );
    final nav = tester.getRect(find.byKey(const ValueKey('navigation')));
    final attribution = tester.getRect(
      find.byKey(const ValueKey('map-attribution-background')),
    );
    expect(attribution.bottom, lessThanOrEqualTo(nav.top - 8));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
