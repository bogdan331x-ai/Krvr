import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/widgets/draggable_glass_tab_strip.dart';
import 'package:flutter_application_ski/ui/liquid_glass.dart';

void main() {
  testWidgets('map tint stays on the draggable indicator without extra blur', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 60,
          child: KrvrLiquidGlassSurface(
            variant: KrvrLiquidGlassVariant.tabBar,
            blur: true,
            child: DraggableGlassTabStrip(
              selectedIndex: 2,
              itemCount: 4,
              onSelected: (_) {},
              activeTint: Colors.orange,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    final indicator = tester.widget<KrvrLiquidGlassSurface>(
      find.descendant(
        of: find.byKey(const ValueKey('glass-tab-indicator')),
        matching: find.byType(KrvrLiquidGlassSurface),
      ),
    );
    expect(indicator.backgroundGradient, krvrMapActiveTabGradient);
    expect(indicator.specularTint, Colors.orange);
  });

  testWidgets('drag follows the finger, clamps, and selects only on release', (
    tester,
  ) async {
    final selected = ValueNotifier(0);
    addTearDown(selected.dispose);
    var mapBuilds = 0;
    var selections = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            Builder(
              builder: (context) {
                mapBuilds++;
                return const SizedBox(height: 100);
              },
            ),
            SizedBox(
              width: 400,
              height: 60,
              child: ValueListenableBuilder<int>(
                valueListenable: selected,
                builder: (context, index, child) => DraggableGlassTabStrip(
                  selectedIndex: index,
                  itemCount: 4,
                  onSelected: (next) {
                    selections++;
                    selected.value = next;
                  },
                  child: Row(
                    children: [
                      for (var i = 0; i < 4; i++)
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => selected.value = i,
                            child: Center(child: Text('tab $i')),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final indicator = find.byKey(const ValueKey('glass-tab-indicator'));
    final initial = tester.getCenter(indicator);
    final gesture = await tester.startGesture(initial);
    await gesture.moveBy(const Offset(70, 0));
    await tester.pump();
    expect(tester.getCenter(indicator).dx - initial.dx, closeTo(70, 0.1));
    expect(selected.value, 0);
    expect(selections, 0);
    expect(mapBuilds, 1);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(selected.value, 1);
    expect(selections, 1);
    expect(mapBuilds, 1);

    final next = await tester.startGesture(tester.getCenter(indicator));
    await next.moveBy(const Offset(1000, 0));
    await tester.pump();
    final strip = tester.getRect(find.byType(DraggableGlassTabStrip));
    expect(tester.getCenter(indicator).dx, closeTo(strip.right - 50, 0.1));
    await next.up();
    await tester.pumpAndSettle();
    expect(selected.value, 3);

    await tester.tap(find.text('tab 0'));
    await tester.pumpAndSettle();
    expect(selected.value, 0);
    await tester.drag(find.text('tab 0'), const Offset(0, -50));
    await tester.pumpAndSettle();
    expect(selected.value, 0);
  });

  testWidgets('cancelled and rejected selections return to the active tab', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 400,
            height: 60,
            child: DraggableGlassTabStrip(
              selectedIndex: 1,
              itemCount: 4,
              onSelected: (_) => attempts++,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    final indicator = find.byKey(const ValueKey('glass-tab-indicator'));
    final origin = tester.getCenter(indicator);
    final cancelled = await tester.startGesture(origin);
    await cancelled.moveBy(const Offset(100, 0));
    await tester.pump();
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(attempts, 0);
    expect(tester.getCenter(indicator).dx, closeTo(origin.dx, 0.1));

    final rejected = await tester.startGesture(origin);
    await rejected.moveBy(const Offset(100, 0));
    await tester.pump();
    await rejected.up();
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(tester.getCenter(indicator).dx, closeTo(origin.dx, 0.1));
  });

  testWidgets('external selection during a drag is not overwritten', (
    tester,
  ) async {
    final selected = ValueNotifier(0);
    addTearDown(selected.dispose);
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 400,
            height: 60,
            child: ValueListenableBuilder<int>(
              valueListenable: selected,
              builder: (context, index, child) => DraggableGlassTabStrip(
                selectedIndex: index,
                itemCount: 4,
                onSelected: (next) {
                  attempts++;
                  selected.value = next;
                },
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    final indicator = find.byKey(const ValueKey('glass-tab-indicator'));
    final gesture = await tester.startGesture(tester.getCenter(indicator));
    await gesture.moveBy(const Offset(90, 0));
    await tester.pump();
    selected.value = 3;
    await tester.pump();
    await gesture.moveBy(const Offset(-50, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(attempts, 0);
    expect(selected.value, 3);
    final strip = tester.getRect(find.byType(DraggableGlassTabStrip));
    expect(tester.getCenter(indicator).dx, closeTo(strip.right - 50, 0.1));
  });
}
