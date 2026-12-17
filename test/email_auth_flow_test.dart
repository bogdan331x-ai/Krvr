import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/auth_screen.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:flutter_application_ski/widgets/legal_document_sheet.dart';

import 'helpers/space_test_fonts.dart';

class _FakeCredential extends Fake implements UserCredential {}

class _FakeAuth extends Fake implements FirebaseAuth {
  String? signInError;
  String? createError;
  final signIns = <(String, String)>[];
  final creations = <(String, String)>[];
  final resets = <String>[];

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    signIns.add((email, password));
    if (signInError case final error?) {
      throw FirebaseAuthException(code: error);
    }
    return _FakeCredential();
  }

  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    creations.add((email, password));
    if (createError case final error?) {
      throw FirebaseAuthException(code: error);
    }
    return _FakeCredential();
  }

  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    ActionCodeSettings? actionCodeSettings,
  }) async {
    resets.add(email);
  }
}

Future<void> settleUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await settleUi(tester);
  await tester.tap(finder);
  await settleUi(tester);
}

Future<void> _openEmailChoice(WidgetTester tester, _FakeAuth auth) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSpaceTheme(),
      home: AuthScreen(auth: auth),
    ),
  );
  await tester.pump(const Duration(seconds: 3));
  await tapVisible(tester, find.text('Sign in / Create account'));
  await tester.enterText(find.byType(TextFormField).first, 'skier@example.com');
  await tapVisible(tester, find.text('Continue'));
}

String fieldValue(WidgetTester tester, int index) => tester
    .widget<TextFormField>(find.byType(TextFormField).at(index))
    .controller!
    .text;

void main() {
  setUpAll(loadSpaceTestFonts);

  testWidgets(
    'email continues to an explicit choice without probing Firebase',
    (tester) async {
      final auth = _FakeAuth();
      await _openEmailChoice(tester, auth);
      expect(find.text('Choose how to continue'), findsOneWidget);
      expect(find.text('Welcome back'), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Create account'), findsOneWidget);
      expect(fieldValue(tester, 0), 'skier@example.com');
      expect(auth.signIns, isEmpty);
      expect(auth.creations, isEmpty);

      await tapVisible(tester, find.text('Use a different email'));
      expect(find.text('Continue'), findsOneWidget);
      expect(fieldValue(tester, 0), 'skier@example.com');
    },
  );

  testWidgets('email choices and consent fit with a small keyboard viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final auth = _FakeAuth();
    await _openEmailChoice(tester, auth);
    await tapVisible(tester, find.text('Create account'));
    expect(find.text('Create your skier account'), findsOneWidget);
    await tapVisible(tester, find.byType(Checkbox));
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final code in ['user-not-found', 'invalid-credential']) {
    testWidgets('$code moves to creation without losing the email', (
      tester,
    ) async {
      final auth = _FakeAuth()..signInError = code;
      await _openEmailChoice(tester, auth);
      await tapVisible(tester, find.text('Sign in'));
      expect(find.text('Welcome back'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      await tapVisible(tester, find.text('Sign in'));

      expect(find.text('Create your skier account'), findsOneWidget);
      expect(fieldValue(tester, 0), 'skier@example.com');
      expect(fieldValue(tester, 1), isEmpty);
      expect(find.byType(LegalConsentField), findsOneWidget);
      expect(
        find.textContaining(
          code == 'user-not-found'
              ? 'No account was found'
              : "We couldn't sign you in",
        ),
        findsOneWidget,
      );
      if (code == 'invalid-credential') {
        expect(find.textContaining('No account was found'), findsNothing);
      }

      await tester.enterText(find.byType(TextFormField).at(1), 'newpass123');
      await tester.enterText(find.byType(TextFormField).at(2), 'newpass123');
      await tapVisible(tester, find.text('Create account'));
      expect(auth.creations, isEmpty);
      expect(find.textContaining('Please accept'), findsOneWidget);
      await tapVisible(tester, find.byType(Checkbox));
      await tapVisible(tester, find.text('Create account'));
      expect(auth.creations, [('skier@example.com', 'newpass123')]);
    });
  }

  testWidgets('an existing account can sign in without creating an account', (
    tester,
  ) async {
    final auth = _FakeAuth();
    await _openEmailChoice(tester, auth);
    await tapVisible(tester, find.text('Sign in'));
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tapVisible(tester, find.text('Sign in'));
    expect(auth.signIns, [('skier@example.com', 'password123')]);
    expect(auth.creations, isEmpty);
    expect(find.text('Welcome back'), findsNothing);
  });

  testWidgets('wrong password and network errors remain on sign-in', (
    tester,
  ) async {
    final auth = _FakeAuth()..signInError = 'wrong-password';
    await _openEmailChoice(tester, auth);
    await tapVisible(tester, find.text('Sign in'));
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tapVisible(tester, find.text('Sign in'));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(auth.signIns, [('skier@example.com', 'password123')]);
    auth.signInError = 'network-request-failed';
    await tapVisible(tester, find.text('Sign in'));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(
      find.text('Check your internet connection and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('ambiguous error allows returning to sign-in and resetting', (
    tester,
  ) async {
    final auth = _FakeAuth()..signInError = 'invalid-credential';
    await _openEmailChoice(tester, auth);
    await tapVisible(tester, find.text('Sign in'));
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tapVisible(tester, find.text('Sign in'));
    await tapVisible(tester, find.text('Already have an account? Sign in'));
    expect(find.text('Welcome back'), findsOneWidget);
    await tapVisible(tester, find.text('Forgot password?'));
    expect(auth.resets, ['skier@example.com']);
    expect(find.textContaining('reset link is on its way'), findsOneWidget);
  });

  testWidgets('existing email during creation returns to sign-in', (
    tester,
  ) async {
    final auth = _FakeAuth()..createError = 'email-already-in-use';
    await _openEmailChoice(tester, auth);
    await tapVisible(tester, find.text('Create account'));
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tapVisible(tester, find.byType(Checkbox));
    await tapVisible(tester, find.text('Create account'));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('An account already uses this email.'), findsOneWidget);
    expect(fieldValue(tester, 0), 'skier@example.com');
  });
}
