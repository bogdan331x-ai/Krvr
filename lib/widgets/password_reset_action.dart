import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../services/password_reset.dart';
import '../theme/space_theme.dart';

class PasswordResetAction extends StatefulWidget {
  const PasswordResetAction({
    super.key,
    required this.email,
    required this.supportsPassword,
    required this.sendResetEmail,
  });

  final String? email;
  final bool supportsPassword;
  final Future<void> Function(String email) sendResetEmail;

  @override
  State<PasswordResetAction> createState() => _PasswordResetActionState();
}

class _PasswordResetActionState extends State<PasswordResetAction> {
  bool _sending = false;
  String? _message;
  bool _error = false;

  Future<void> _send() async {
    final email = widget.email?.trim();
    if (email == null || email.isEmpty) {
      setState(() {
        _error = true;
        _message = 'No email address is associated with this account.';
      });
      return;
    }
    if (!widget.supportsPassword) {
      setState(() {
        _error = true;
        _message = 'This account does not use an email password. Use your sign-in provider to manage access.';
      });
      return;
    }
    setState(() {
      _sending = true;
      _message = null;
    });
    String? error;
    try {
      await widget.sendResetEmail(email);
    } on FirebaseAuthException catch (exception) {
      if (exception.code != 'user-not-found') {
        error = passwordResetErrorMessage(exception.code);
      }
    } on Exception catch (exception, stackTrace) {
      debugPrint('Password reset failed: $exception\n$stackTrace');
      error = passwordResetErrorMessage('unknown');
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _error = error != null;
      _message =
          error ??
          'If an account exists for $email, a reset link is on its way. Check your inbox and spam folder.';
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton.icon(
        onPressed: _sending ? null : _send,
        icon: _sending
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.lock_reset),
        label: Text(_sending ? 'Sending reset email…' : 'Reset password'),
      ),
      if (_message != null)
        Padding(
          padding: const EdgeInsets.only(left: 12, right: 12, bottom: 8),
          child: Text(
            _message!,
            style: TextStyle(
              color: _error ? SpacePalette.orangeLight : SpacePalette.text,
              fontSize: 12,
            ),
          ),
        ),
    ],
  );
}
