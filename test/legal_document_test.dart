import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/auth_screen.dart';
import 'package:flutter_application_ski/legal/legal_texts.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:flutter_application_ski/widgets/legal_document_sheet.dart';

import 'helpers/space_test_fonts.dart';

Future<void> tapConsentLink(WidgetTester tester, String label) async {
  final finder = find.descendant(
    of: find.byType(LegalConsentField),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is RichText &&
          widget.text.toPlainText().contains('I accept the '),
    ),
  );
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final text = paragraph.text.toPlainText();
  final start = text.indexOf(label);
  expect(start, greaterThanOrEqualTo(0));
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: start + label.length),
  );
  await tester.tapAt(paragraph.localToGlobal(boxes.first.toRect().center));
}

Future<void> tapWelcomeLegalLink(WidgetTester tester, String label) async {
  final finder = find.byWidgetPredicate(
    (widget) =>
        widget is RichText &&
        widget.text.toPlainText().startsWith('By continuing, you agree to '),
  );
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final start = paragraph.text.toPlainText().indexOf(label);
  expect(start, greaterThanOrEqualTo(0));
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: start + label.length),
  );
  await tester.tapAt(paragraph.localToGlobal(boxes.first.toRect().center));
}

void main() {
  setUpAll(loadSpaceTestFonts);

  testWidgets('consent is required and both documents open and scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final formKey = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: SafeArea(
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(children: [TextFormField(), LegalConsentField()]),
              ),
            ),
          ),
        ),
      ),
    );
    expect(formKey.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.textContaining('Please accept'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'skier@example.com');
    for (final document in [
      ('Terms & Conditions', kTermsAndConditionsText),
      ('Privacy Policy', kPrivacyPolicyText),
    ]) {
      await tapConsentLink(tester, document.$1);
      await tester.pumpAndSettle();
      expect(find.byType(LegalDocumentSheet), findsOneWidget);
      expect(find.text(document.$1), findsOneWidget);
      expect(find.text(document.$2), findsOneWidget);
      final scroll = find
          .descendant(
            of: find.byType(LegalDocumentSheet),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(scroll, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(scroll).position.pixels,
        greaterThan(0),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('skier@example.com'), findsOneWidget);
    }

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(formKey.currentState!.validate(), isTrue);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(formKey.currentState!.validate(), isFalse);
  });

  testWidgets('Google requires consent before starting sign-in', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildSpaceTheme(), home: const AuthScreen()),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.text('Google'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Continue with Google').last);
    await tester.pump();
    expect(find.textContaining('Please accept'), findsOneWidget);
    expect(find.byType(Checkbox), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Google'), findsOneWidget);
    await tester.tap(find.text('Google'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Continue with Google').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Checkbox), findsNothing);
    expect(
      find.text('Authentication failed. Please try again.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome notice opens both legal documents', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildSpaceTheme(), home: const AuthScreen()),
    );
    await tester.pump(const Duration(seconds: 3));
    final notice = find.byWidgetPredicate(
      (widget) =>
          widget is LegalAgreementText &&
          widget.prefix == 'By continuing, you agree to ',
    );
    await tester.ensureVisible(notice);
    await tester.pump();
    for (final document in [
      ('Terms & Conditions', kTermsAndConditionsText),
      ('Privacy Policy', kPrivacyPolicyText),
    ]) {
      await tapWelcomeLegalLink(tester, document.$1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LegalDocumentSheet), findsOneWidget);
      expect(find.text(document.$1), findsOneWidget);
      expect(find.text(document.$2), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(tester.takeException(), isNull);
  });
}
