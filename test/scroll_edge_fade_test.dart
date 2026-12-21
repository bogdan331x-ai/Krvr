import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/widgets/scroll_edge_fade.dart';
import 'package:material_ui/material_ui.dart';

Future<int> _redAt(WidgetTester tester, int y) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('fade-capture')),
  );
  final result = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return bytes!.getUint8((y * image.width + 100) * 4);
    } finally {
      image.dispose();
    }
  });
  return result!;
}

void main() {
  testWidgets('vertical fade follows scroll edges without blocking touches', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const EdgeFadeScrollBehavior(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: const ValueKey('fade-capture'),
              child: ColoredBox(
                color: Colors.black,
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: ListView.builder(
                    controller: controller,
                    physics: const ClampingScrollPhysics(),
                    itemExtent: 100,
                    itemCount: 6,
                    itemBuilder: (_, _) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => taps++,
                      child: const ColoredBox(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(await _redAt(tester, 2), greaterThan(245));
    expect(await _redAt(tester, 178), greaterThan(245));
    expect(await _redAt(tester, 198), lessThan(80));
    await tester.tapAt(const Offset(100, 195));
    expect(taps, 1);

    controller.jumpTo(150);
    await tester.pumpAndSettle();
    expect(await _redAt(tester, 2), lessThan(80));
    expect(await _redAt(tester, 22), greaterThan(245));
    expect(await _redAt(tester, 178), greaterThan(245));
    expect(await _redAt(tester, 198), lessThan(80));

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(await _redAt(tester, 2), lessThan(80));
    expect(await _redAt(tester, 198), greaterThan(245));
  });

  testWidgets('reversed and resized lists fade only obscured content', (
    tester,
  ) async {
    var count = 3;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const EdgeFadeScrollBehavior(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: const ValueKey('fade-capture'),
              child: ColoredBox(
                color: Colors.black,
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: StatefulBuilder(
                    builder: (context, setState) {
                      update = setState;
                      return ListView.builder(
                        reverse: true,
                        itemCount: count,
                        itemExtent: 200,
                        itemBuilder: (_, _) =>
                            const ColoredBox(color: Colors.white),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(await _redAt(tester, 2), lessThan(80));
    expect(await _redAt(tester, 198), greaterThan(245));
    update(() => count = 1);
    await tester.pumpAndSettle();
    expect(await _redAt(tester, 2), greaterThan(245));
    expect(await _redAt(tester, 198), greaterThan(245));
  });

  testWidgets('horizontal lists are not faded', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const EdgeFadeScrollBehavior(),
        home: Scaffold(
          body: ListView(
            scrollDirection: Axis.horizontal,
            children: const [SizedBox(width: 1200)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ScrollEdgeFade), findsNothing);
  });
}
