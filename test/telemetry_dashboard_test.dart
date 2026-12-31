import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/widgets/telemetry_dashboard.dart';
import 'package:flutter_application_ski/widgets/scroll_edge_fade.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:flutter_application_ski/ui/liquid_glass.dart';

import 'helpers/space_test_fonts.dart';

void main() {
  setUpAll(loadSpaceTestFonts);
  for (final screenHeight in [600.0, 1200.0]) {
    for (final safeBottom in [0.0, 24.0]) {
      testWidgets(
        'compact controls at $screenHeight height and $safeBottom safe area',
        (tester) async {
          tester.view.physicalSize = Size(400, screenHeight);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          tester.view.padding = FakeViewPadding(bottom: safeBottom);
          tester.view.viewPadding = FakeViewPadding(bottom: safeBottom);
          addTearDown(tester.view.resetPadding);
          addTearDown(tester.view.resetViewPadding);
          var recording = false;
          var paused = false;
          var mapTaps = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: buildSpaceTheme(),
              scrollBehavior: const EdgeFadeScrollBehavior(),
              home: Scaffold(
                extendBody: true,
                bottomNavigationBar: const SafeArea(
                  top: false,
                  minimum: EdgeInsets.only(bottom: 7),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: SizedBox(
                      key: ValueKey('navigation-bar'),
                      height: 74,
                    ),
                  ),
                ),
                body: StatefulBuilder(
                  builder: (context, setState) => TelemetryDashboard(
                    isRecording: recording,
                    isPaused: paused,
                    routeMap: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => mapTaps++,
                      child: const SizedBox.expand(),
                    ),
                    speedKmh: 0,
                    maxSpeedKmh: 0,
                    duration: '00:00:00',
                    distanceKm: 0,
                    downhillKm: 0,
                    verticalM: 0,
                    lifts: 0,
                    pisteCount: 0,
                    liftCount: 0,
                    altitudeM: 0,
                    onStartStop: () => setState(() => recording = !recording),
                    onPauseResume: () => setState(() => paused = !paused),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final gradientFinder = find.byKey(
            const ValueKey('telemetry-bottom-gradient'),
          );
          final gradientRect = tester.getRect(gradientFinder);
          final dashboardRect = tester.getRect(find.byType(TelemetryDashboard));
          final navigationRect = tester.getRect(
            find.byKey(const ValueKey('navigation-bar')),
          );
          expect(gradientRect.bottom, dashboardRect.bottom);
          expect(gradientRect.top, lessThan(navigationRect.top));
          final background = tester.widget<DecoratedBox>(gradientFinder);
          final gradient =
              (background.decoration as BoxDecoration).gradient
                  as LinearGradient;
          expect(gradient.colors.first.a, 0);
          // The panel continues behind the tab bar, down to the screen edge.
          expect(gradient.colors.last.a, 1);
          expect(
            tester
                .getRect(find.byKey(const ValueKey('telemetry-stats-sheet')))
                .bottom,
            dashboardRect.bottom,
          );

          void expectAboveNavigation(String label) {
            final barTop = tester
                .getTopLeft(find.byKey(const ValueKey('navigation-bar')))
                .dy;
            final button = find.widgetWithText(FilledButton, label);
            expect(barTop - tester.getBottomLeft(button).dy, 12);
            expect(
              tester
                  .getBottomLeft(
                    find.byKey(const ValueKey('telemetry-primary-stats')),
                  )
                  .dy,
              lessThanOrEqualTo(tester.getTopLeft(button).dy),
            );
          }

          void expectCompact(String label) {
            final buttonTop = tester
                .getTopLeft(find.widgetWithText(FilledButton, label))
                .dy;
            final statsBottom = tester
                .getBottomLeft(
                  find.byKey(const ValueKey('telemetry-primary-stats')),
                )
                .dy;
            expect(buttonTop - statsBottom, inInclusiveRange(0, 12));
          }

          void expectSheetStartsAtHandle() {
            final sheetTop = tester
                .getTopLeft(find.byKey(const ValueKey('telemetry-stats-sheet')))
                .dy;
            final handleTop = tester
                .getTopLeft(
                  find.byKey(const ValueKey('telemetry-sheet-handle')),
                )
                .dy;
            expect(handleTop - sheetTop, inInclusiveRange(0, 16));
            expect(handleTop - gradientRect.top, inInclusiveRange(0, 30));
          }

          expectAboveNavigation('Start Session');
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('telemetry-stats-sheet')),
              matching: find.byType(ScrollEdgeFade),
            ),
            findsOneWidget,
          );
          expect(
            find.ancestor(
              of: find.widgetWithText(FilledButton, 'Start Session'),
              matching: find.byType(ScrollEdgeFade),
            ),
            findsNothing,
          );
          expectCompact('Start Session');
          expectSheetStartsAtHandle();
          await tester.tapAt(
            Offset(
              5,
              tester
                      .getTopLeft(
                        find.byKey(const ValueKey('telemetry-stats-sheet')),
                      )
                      .dy -
                  5,
            ),
          );
          await tester.pumpAndSettle();
          expect(mapTaps, 1);
          await tester.tap(find.text('Start Session'));
          await tester.pumpAndSettle();
          expectAboveNavigation('Pause');
          expectAboveNavigation('Stop');
          expectCompact('Pause');
          expectCompact('Stop');
          await tester.tap(find.text('Pause'));
          await tester.pumpAndSettle();
          expectAboveNavigation('Resume');
          expectAboveNavigation('Stop');
          expectCompact('Resume');
          await tester.tap(
            find.byKey(const ValueKey('telemetry-sheet-handle')),
          );
          await tester.pumpAndSettle();
          expectAboveNavigation('Resume');
          expectAboveNavigation('Stop');
          await tester.tap(
            find.byKey(const ValueKey('telemetry-sheet-handle')),
          );
          await tester.pumpAndSettle();
          expectCompact('Resume');
          expectSheetStartsAtHandle();
          await tester.tap(find.text('Stop'));
          await tester.pumpAndSettle();
          expectAboveNavigation('Start Session');
          expectCompact('Start Session');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final textScale in [1.5, 2.0]) {
    testWidgets('collapsed stats remain visible at $textScale text scale', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSpaceTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: TelemetryDashboard(
              isRecording: false,
              isPaused: false,
              routeMap: const SizedBox(),
              speedKmh: 0,
              maxSpeedKmh: 0,
              duration: '00:00:00',
              distanceKm: 0,
              downhillKm: 0,
              verticalM: 0,
              lifts: 0,
              pisteCount: 0,
              liftCount: 0,
              altitudeM: 0,
              onStartStop: () {},
              onPauseResume: () {},
            ),
          ),
        ),
      );
      final sheet = tester.getRect(
        find.byKey(const ValueKey('telemetry-stats-sheet')),
      );
      final handle = tester.getRect(
        find.byKey(const ValueKey('telemetry-sheet-handle')),
      );
      final stats = tester.getRect(
        find.byKey(const ValueKey('telemetry-primary-stats')),
      );
      final button = tester.getRect(
        find.widgetWithText(FilledButton, 'Start Session'),
      );
      expect(handle.top, greaterThanOrEqualTo(sheet.top));
      expect(stats.bottom, lessThanOrEqualTo(sheet.bottom));
      expect(button.top - stats.bottom, inInclusiveRange(0, 12));
      expect(handle.top - sheet.top, inInclusiveRange(0, 20));
    });
  }

  testWidgets('split controls fit a compact screen with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var paused = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TelemetryDashboard(
              isRecording: true,
              isPaused: paused,
              routeMap: const SizedBox(),
              speedKmh: 0,
              maxSpeedKmh: 0,
              duration: '00:00:00',
              distanceKm: 0,
              downhillKm: 0,
              verticalM: 0,
              lifts: 0,
              pisteCount: 0,
              liftCount: 0,
              altitudeM: 0,
              onStartStop: () {},
              onPauseResume: () => setState(() => paused = !paused),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stats sheet expands by dragging on a compact phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          extendBody: true,
          bottomNavigationBar: const SafeArea(
            top: false,
            minimum: EdgeInsets.only(bottom: 7),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: SizedBox(height: 74),
            ),
          ),
          body: TelemetryDashboard(
            isRecording: false,
            isPaused: false,
            routeMap: const SizedBox(),
            speedKmh: 0,
            maxSpeedKmh: 0,
            duration: '00:00:00',
            distanceKm: 0,
            downhillKm: 0,
            verticalM: 0,
            lifts: 0,
            pisteCount: 0,
            liftCount: 0,
            altitudeM: 0,
            onStartStop: () {},
            onPauseResume: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('telemetry-sheet-handle')),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(find.text('Vertical drop'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('telemetry controls and expandable stats preserve route', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var recording = false;
    var paused = false;
    var stops = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TelemetryDashboard(
              isRecording: recording,
              isPaused: paused,
              routeMap: const SizedBox(key: ValueKey('telemetry-map')),
              speedKmh: 12,
              maxSpeedKmh: 35,
              duration: '00:10:00',
              distanceKm: 2,
              downhillKm: 1,
              verticalM: 200,
              lifts: 1,
              pisteCount: 5,
              liftCount: 2,
              altitudeM: 1200,
              onStartStop: () => setState(() {
                if (recording) stops++;
                recording = !recording;
                paused = false;
              }),
              onPauseResume: () => setState(() => paused = !paused),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start Session'), findsOneWidget);
    expect(find.text('Max speed'), findsOneWidget);
    expect(find.text('Duration'), findsOneWidget);
    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('Vertical drop'), findsNothing);
    expect(find.textContaining('Avg speed'), findsNothing);
    expect(find.byKey(const ValueKey('telemetry-map')), findsOneWidget);
    expect(find.byTooltip('Fit recorded route'), findsNothing);
    expect(find.text('Satellite'), findsNothing);
    expect(find.text('Light'), findsNothing);
    final primaryStats = find.byKey(const ValueKey('telemetry-primary-stats'));
    expect(
      find.descendant(of: primaryStats, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    final dividers = find.byKey(const ValueKey('telemetry-stat-divider'));
    expect(dividers, findsNWidgets(2));
    expect(tester.getSize(dividers.first), const Size(1, 28));
    final startButton = find.widgetWithText(FilledButton, 'Start Session');
    final leftSurface = find.byKey(const ValueKey('session-left-surface'));
    final rightSurface = find.byKey(const ValueKey('session-right-surface'));
    final controlStrip = find.byKey(const ValueKey('session-controls-strip'));
    void expectIndependentSurfaces() {
      expect(
        find.descendant(
          of: controlStrip,
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      final surfaces = [
        tester.getRect(leftSurface),
        if (rightSurface.evaluate().isNotEmpty) tester.getRect(rightSurface),
      ];
      final decorations = find.descendant(
        of: controlStrip,
        matching: find.byType(DecoratedBox),
      );
      for (final element in decorations.evaluate()) {
        final rect = tester.getRect(find.byWidget(element.widget));
        expect(
          surfaces.any(
            (surface) =>
                rect.left >= surface.left - 0.01 &&
                rect.top >= surface.top - 0.01 &&
                rect.right <= surface.right + 0.01 &&
                rect.bottom <= surface.bottom + 0.01,
          ),
          isTrue,
          reason: 'A decoration extends outside the individual button surfaces',
        );
      }
    }

    final initialSurface = tester.getRect(leftSurface);
    final fullWidth = initialSurface.width;
    expectIndependentSurfaces();
    expect(tester.getBottomLeft(startButton).dy, 794);
    final startStyle = tester.widget<FilledButton>(startButton).style!;
    final startShape = startStyle.shape!.resolve(<WidgetState>{});
    expect(
      (startShape as RoundedRectangleBorder).borderRadius,
      BorderRadius.circular(12),
    );
    await tester.tap(find.text('Start Session'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final leftDuringSplit = tester.getRect(leftSurface);
    final rightDuringSplit = tester.getRect(rightSurface);
    expect(leftDuringSplit.width, greaterThan((fullWidth - 12) / 2));
    expect(leftDuringSplit.width, lessThan(fullWidth));
    expect(rightDuringSplit.width, closeTo(leftDuringSplit.width, 0.1));
    expect(leftDuringSplit.left, closeTo(initialSurface.left, 0.1));
    expect(rightDuringSplit.right, closeTo(initialSurface.right, 0.1));
    expectIndependentSurfaces();
    final pauseGesture = await tester.startGesture(
      tester.getCenter(find.text('Pause')),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await pauseGesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    expect(find.byKey(const ValueKey('session-split-row')), findsOneWidget);
    final leftFinal = tester.getRect(leftSurface);
    final rightFinal = tester.getRect(rightSurface);
    // The Stop glass fills its half instead of hugging the label.
    expect(
      tester.getSize(find.widgetWithText(FilledButton, 'Stop')),
      rightFinal.size,
    );
    expect(leftFinal.left, closeTo(initialSurface.left, 0.01));
    expect(rightFinal.right, closeTo(initialSurface.right, 0.01));
    expect(rightFinal.left - leftFinal.right, closeTo(12, 0.01));
    expect(leftFinal.width, closeTo(rightFinal.width, 0.01));
    expectIndependentSurfaces();
    final pauseButton = find.widgetWithText(FilledButton, 'Pause');
    final stopButton = find.widgetWithText(FilledButton, 'Stop');
    for (final (surface, accent) in [
      (leftSurface, SpacePalette.orange),
      (rightSurface, SpacePalette.red),
    ]) {
      final glass = tester.widget<KrvrLiquidGlassSurface>(
        find.descendant(
          of: surface,
          matching: find.byType(KrvrLiquidGlassSurface),
        ),
      );
      expect(glass.tint, accent);
      expect(glass.specularTint, accent);
      expect(glass.blur, isFalse);
      expect(
        find.descendant(of: surface, matching: find.byType(ClipRRect)),
        findsOneWidget,
      );
    }
    for (final button in [pauseButton, stopButton]) {
      expect(tester.getBottomLeft(button).dy, 794);
      final shape = tester
          .widget<FilledButton>(button)
          .style!
          .shape!
          .resolve(<WidgetState>{});
      expect(
        (shape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(12),
      );
    }
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('SESSION PAUSED'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('telemetry-sheet-handle')));
    await tester.pumpAndSettle();
    expect(find.text('Vertical drop'), findsOneWidget);
    expect(find.text('Lifts taken'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.widgetWithText(FilledButton, 'Stop')).dy,
      794,
    );
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('SESSION PAUSED'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      tester.getSize(leftSurface).width,
      greaterThan((fullWidth - 12) / 2),
    );
    expect(tester.getSize(leftSurface).width, lessThan(fullWidth));
    expectIndependentSurfaces();
    await tester.pumpAndSettle();
    expect(stops, 1);
    expect(find.text('Start Session'), findsOneWidget);
    expectIndependentSurfaces();
    await tester.tap(find.text('Start Session'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final stopGesture = await tester.startGesture(
      tester.getCenter(find.text('Stop')),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await stopGesture.up();
    await tester.pumpAndSettle();
    expect(stops, 2);
    expect(find.text('Start Session'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restored and reduced-motion sessions show their final state', (
    tester,
  ) async {
    var recording = true;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TelemetryDashboard(
              isRecording: recording,
              isPaused: recording,
              routeMap: const SizedBox(),
              speedKmh: 0,
              maxSpeedKmh: 0,
              duration: '00:00:00',
              distanceKm: 0,
              downhillKm: 0,
              verticalM: 0,
              lifts: 0,
              pisteCount: 0,
              liftCount: 0,
              altitudeM: 0,
              onStartStop: () => setState(() => recording = !recording),
              onPauseResume: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    expect(find.text('Start Session'), findsNothing);
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(find.text('Start Session'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
    await tester.tap(find.text('Start Session'));
    await tester.pump();
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
  });
}
