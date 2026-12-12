import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, TextFormField;

import 'package:flutter_application_ski/auth_screen.dart';
import 'package:flutter_application_ski/main.dart' as app;

void main() {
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
    expect(
      find.textContaining('Firebase is unavailable'),
      findsOneWidget,
    );
  });

  testWidgets('sign-in form switches to registration fields', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    expect(find.text('Sign in to Krvr'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));

    await tester.tap(find.text('New to the mountain? Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Create your skier account'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(3));
  });

  testWidgets('registration validates matching passwords', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
    await tester.tap(find.text('New to the mountain? Create account'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'skier@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'mountain-pass');
    await tester.enterText(find.byType(TextFormField).at(2), 'different-pass');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match.'), findsOneWidget);
  });
}
