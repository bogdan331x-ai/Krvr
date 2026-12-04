import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show MaterialApp, TextFormField;

import 'package:flutter_application_ski/auth_screen.dart';

void main() {
  testWidgets('sign-in form switches to registration fields', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    expect(find.text('Sign in to your ski tracker'), findsOneWidget);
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

    await tester.enterText(find.byType(TextFormField).at(0), 'skier@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'mountain-pass');
    await tester.enterText(find.byType(TextFormField).at(2), 'different-pass');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match.'), findsOneWidget);
  });
}
