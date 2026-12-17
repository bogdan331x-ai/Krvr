import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/widgets/password_reset_action.dart';

void main() {
  Widget app({
    String? email = 'skier@example.com',
    bool supportsPassword = true,
    required Future<void> Function(String) send,
  }) => MaterialApp(
    home: Scaffold(
      body: PasswordResetAction(
        email: email,
        supportsPassword: supportsPassword,
        sendResetEmail: send,
      ),
    ),
  );

  testWidgets('sends to account email and prevents duplicate requests', (
    tester,
  ) async {
    final pending = Completer<void>();
    final emails = <String>[];
    await tester.pumpWidget(
      app(
        send: (email) {
          emails.add(email);
          return pending.future;
        },
      ),
    );
    await tester.tap(find.text('Reset password'));
    await tester.pump();
    expect(find.text('Sending reset email…'), findsOneWidget);
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
    expect(emails, ['skier@example.com']);
    pending.complete();
    await tester.pump();
    expect(find.textContaining('reset link is on its way'), findsOneWidget);
  });

  for (final (code, message) in [
    ('invalid-email', 'Enter a valid email address.'),
    ('too-many-requests', 'Too many reset requests.'),
    ('network-request-failed', 'Check your internet connection'),
    ('user-not-found', 'reset link is on its way'),
    ('user-token-expired', 'Your session has expired'),
  ]) {
    testWidgets('reset reports $code safely', (tester) async {
      await tester.pumpWidget(
        app(send: (_) async => throw FirebaseAuthException(code: code)),
      );
      await tester.tap(find.text('Reset password'));
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);
      expect(find.textContaining(code), findsNothing);
    });
  }

  testWidgets('provider-only account explains that it has no password', (
    tester,
  ) async {
    var called = false;
    await tester.pumpWidget(
      app(supportsPassword: false, send: (_) async => called = true),
    );
    await tester.tap(find.text('Reset password'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('does not use an email password'),
      findsOneWidget,
    );
    expect(called, isFalse);
  });

  testWidgets('missing account email is reported without a request', (
    tester,
  ) async {
    var called = false;
    await tester.pumpWidget(app(email: null, send: (_) async => called = true));
    await tester.tap(find.text('Reset password'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No email address'), findsOneWidget);
    expect(called, isFalse);
  });
}
