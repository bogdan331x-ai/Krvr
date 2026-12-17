import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../legal/legal_texts.dart';
import '../theme/space_theme.dart';

Future<void> showLegalDocumentSheet(
  BuildContext context, {
  required String title,
  required String text,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => LegalDocumentSheet(title: title, text: text),
  );
}

class LegalDocumentSheet extends StatelessWidget {
  const LegalDocumentSheet({
    super.key,
    required this.title,
    required this.text,
  });

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: 0.9,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: SpacePalette.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: SpacePalette.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: SpacePalette.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: SpacePalette.orange),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: SpacePalette.border),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                child: SelectableText(
                  text,
                  style: const TextStyle(
                    color: SpacePalette.text,
                    fontSize: 14,
                    height: 1.6,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class LegalConsentField extends FormField<bool> {
  LegalConsentField({super.key, super.enabled = true})
    : super(
        initialValue: false,
        validator: (value) => value == true
            ? null
            : 'Please accept the Terms & Conditions and Privacy Policy.',
        builder: (state) => _LegalConsent(
          value: state.value ?? false,
          enabled: state.widget.enabled,
          error: state.errorText,
          onChanged: state.didChange,
        ),
      );
}

class _LegalConsent extends StatelessWidget {
  const _LegalConsent({
    required this.value,
    required this.enabled,
    required this.error,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final String? error;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Checkbox(
            value: value,
            onChanged: enabled
                ? (value) => onChanged(value ?? false)
                : null,
            activeColor: SpacePalette.orange,
            checkColor: SpacePalette.background,
            semanticLabel: 'I accept the Terms & Conditions and Privacy Policy',
          ),
          const Expanded(
            child: LegalAgreementText(prefix: 'I accept the '),
          ),
        ],
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(left: 12, top: 4),
          child: Text(
            error!,
            style: const TextStyle(color: SpacePalette.red, fontSize: 12),
          ),
        ),
    ],
  );
}

class LegalAgreementText extends StatefulWidget {
  const LegalAgreementText({
    super.key,
    required this.prefix,
    this.textAlign = TextAlign.start,
    this.style = const TextStyle(
      color: SpacePalette.text,
      fontSize: 13,
      height: 1.4,
    ),
    this.linkStyle = const TextStyle(
      color: SpacePalette.orangeLight,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
    ),
  });

  final String prefix;
  final TextAlign textAlign;
  final TextStyle style;
  final TextStyle linkStyle;

  @override
  State<LegalAgreementText> createState() => _LegalAgreementTextState();
}

class _LegalAgreementTextState extends State<LegalAgreementText> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()
    ..onTap = () => showLegalDocumentSheet(
      context,
      title: 'Terms & Conditions',
      text: kTermsAndConditionsText,
    );
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()
    ..onTap = () => showLegalDocumentSheet(
      context,
      title: 'Privacy Policy',
      text: kPrivacyPolicyText,
    );

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: widget.prefix,
      children: [
        TextSpan(
          text: 'Terms & Conditions',
          recognizer: _terms,
          style: widget.linkStyle,
        ),
        const TextSpan(text: ' and '),
        TextSpan(
          text: 'Privacy Policy',
          recognizer: _privacy,
          style: widget.linkStyle,
        ),
      ],
    ),
    textAlign: widget.textAlign,
    style: widget.style,
  );
}
