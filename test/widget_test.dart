import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_application_ski/auth_screen.dart';
import 'package:flutter_application_ski/main.dart' as app;
import 'package:flutter_application_ski/models/krvr_rank.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:flutter_application_ski/widgets/legal_document_sheet.dart';

import 'helpers/space_test_fonts.dart';

void main() {
  setUpAll(() async {
    await loadSpaceTestFonts();
    final loader = FontLoader(krvrDisplayFontFamily)
      ..addFont(rootBundle.load('assets/fonts/michroma/Michroma-Regular.ttf'));
    await loader.load();
  });
  testWidgets('Firebase startup failure shows an error instead of the app', (
    WidgetTester tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final previousErrorHandler = FlutterError.onError;
    final errors = <FlutterErrorDetails>[];
    FlutterError.onError = errors.add;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      FlutterError.onError = previousErrorHandler;
    });

    await tester.runAsync(() => app.main().timeout(const Duration(seconds: 5)));
    await tester.pump();

    expect(errors, hasLength(1));
    expect(find.textContaining('Firebase is unavailable'), findsOneWidget);
  });

  testWidgets('landing screen shows welcome title and both sign-in options', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildSpaceTheme(), home: const AuthScreen()),
    );
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Sign in / Create account'), findsOneWidget);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('W'), findsOneWidget);

    await tester.tap(find.text('Sign in / Create account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('tagline starts only after the title animation finishes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildSpaceTheme(), home: const AuthScreen()),
    );
    final tagline = find.byKey(const ValueKey('auth-tagline-opacity'));
    double opacity() => tester.widget<Opacity>(tagline).opacity;
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(opacity(), 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(opacity(), greaterThan(0));
    expect(opacity(), lessThan(1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(opacity(), 1);
  });

  testWidgets('welcome title stays centered on exactly two lines', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final (size, scale) in [
      (const Size(320, 480), 1.3),
      (const Size(320, 600), 2.0),
      (const Size(800, 600), 1.0),
    ]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(
        MaterialApp(theme: buildSpaceTheme(), home: const AuthScreen()),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));

      final firstLine = find.byKey(const ValueKey('auth-title-line-0'));
      final secondLine = find.byKey(const ValueKey('auth-title-line-11'));
      final firstRect = tester.getRect(firstLine);
      final secondRect = tester.getRect(secondLine);
      expect(firstRect.center.dx, closeTo(size.width / 2, 0.1));
      expect(secondRect.center.dx, closeTo(size.width / 2, 0.1));
      expect(firstRect.left, greaterThanOrEqualTo(0));
      expect(firstRect.right, lessThanOrEqualTo(size.width));
      expect(secondRect.top, greaterThanOrEqualTo(firstRect.bottom));
      expect(secondRect.left, greaterThanOrEqualTo(0));
      expect(secondRect.right, lessThanOrEqualTo(size.width));

      final welcomeLetters = find.descendant(
        of: firstLine,
        matching: find.byType(Text),
      );
      expect(
        tester.widgetList<Text>(welcomeLetters).map((text) => text.data).join(),
        'Welcometo',
      );
      final letters = find.descendant(
        of: secondLine,
        matching: find.byType(Text),
      );
      expect(
        tester.widgetList<Text>(letters).map((text) => text.data),
        ['K', 'r', 'v', 'r'],
      );
      for (final element in letters.evaluate()) {
        final letter = find.byElementPredicate(
          (candidate) => candidate == element,
        );
        expect(tester.getRect(letter).top, closeTo(secondRect.top, 0.1));
        expect((element.widget as Text).style?.color, SpacePalette.orangeLight);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('welcome text, mountains, notice and buttons do not overlap', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in [const Size(320, 480), const Size(800, 600)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(theme: buildSpaceTheme(), home: const AuthScreen()),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      final title = find.byKey(const ValueKey('auth-title'));
      final tagline = find.text('Track every run. Own the mountain.');
      final mountains = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter.runtimeType.toString() == '_MountainSketchPainter',
      );
      final notice = find.byWidgetPredicate(
        (widget) =>
            widget is LegalAgreementText &&
            widget.prefix == 'By continuing, you agree to ',
      );
      expect(
        tester.getRect(title).bottom,
        lessThan(tester.getRect(tagline).top),
      );
      expect(
        tester.getRect(tagline).bottom,
        lessThan(tester.getRect(mountains).top),
      );
      expect(
        tester.getRect(mountains).bottom,
        lessThan(tester.getRect(notice).top),
      );
      expect(
        tester.getRect(notice).bottom,
        lessThan(tester.getRect(find.text('Sign in / Create account')).top),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('mountain sketch reaches both screen edges', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final width in [320.0, 800.0]) {
      tester.view.physicalSize = Size(width, 600);
      await tester.pumpWidget(
        MaterialApp(theme: buildSpaceTheme(), home: const AuthScreen()),
      );
      await tester.pump(const Duration(seconds: 3));
      final sketch = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter.runtimeType.toString() == '_MountainSketchPainter',
      );
      expect(sketch, findsOneWidget);
      expect(tester.getRect(sketch).left, closeTo(0, 0.01));
      expect(tester.getRect(sketch).right, closeTo(width, 0.01));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('login remains usable on a small screen with the keyboard open', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(theme: buildSpaceTheme(), home: const AuthScreen()),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.ensureVisible(find.text('Sign in / Create account'));
    await tester.tap(find.text('Sign in / Create account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextFormField), 'skier@example.com');
    await tester.ensureVisible(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Continue'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mountains animate and respect reduced motion', (tester) async {
    var reduceMotion = false;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: reduceMotion),
              child: const AuthScreen(),
            );
          },
        ),
      ),
    );
    final sketch = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter.runtimeType.toString() == '_MountainSketchPainter',
    );
    var repaints = 0;
    void onRepaint() => repaints++;
    final painter = tester.widget<CustomPaint>(sketch).painter!;
    painter.addListener(onRepaint);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(seconds: 1));
    expect(repaints, greaterThan(0));
    painter.removeListener(onRepaint);

    update(() => reduceMotion = true);
    await tester.pump();
    final reducedPainter = tester.widget<CustomPaint>(sketch).painter!;
    reducedPainter.addListener(onRepaint);
    repaints = 0;
    await tester.pump(const Duration(seconds: 1));
    expect(repaints, 0);
    reducedPainter.removeListener(onRepaint);
    expect(tester.takeException(), isNull);
  });

  test('rank tiers unlock at 10 and 25 qualifying activities', () {
    expect(KrvrRank.forCount(0), KrvrRank.tier1);
    expect(KrvrRank.forCount(9), KrvrRank.tier1);
    expect(KrvrRank.forCount(10), KrvrRank.tier2);
    expect(KrvrRank.forCount(25), KrvrRank.tier3);
    expect(isQualifyingActivity(durationSeconds: 3600, distanceKm: 5), isTrue);
    expect(isQualifyingActivity(durationSeconds: 3599, distanceKm: 9), isFalse);
    expect(
      isQualifyingActivity(durationSeconds: 7200, distanceKm: 4.9),
      isFalse,
    );
  });
}
