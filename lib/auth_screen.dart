import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'theme/space_theme.dart';

const _authObsidian = SpacePalette.background;
const _authSlate = SpacePalette.surface;
const _authIvory = SpacePalette.text;
const _authMuted = SpacePalette.muted;
const _authGold = SpacePalette.orange;
const _authBlue = SpacePalette.blue;

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isRegistering = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (_isRegistering) {
        await auth.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      } else {
        await auth.signInWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      }
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = _messageFor(error.code));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  String _messageFor(String code) => switch (code) {
    'email-already-in-use' => 'An account already uses this email.',
    'invalid-email' => 'Enter a valid email address.',
    'weak-password' => 'Choose a password with at least 6 characters.',
    'user-not-found' ||
    'wrong-password' ||
    'invalid-credential' => 'Email or password is incorrect.',
    'too-many-requests' => 'Too many attempts. Try again shortly.',
    'network-request-failed' => 'Check your internet connection and try again.',
    _ => 'Authentication failed. Please try again.',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _authObsidian,
      body: SpaceBackground(
        child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _authSlate.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(color: SpacePalette.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.downhill_skiing,
                          color: _authGold,
                          size: 40,
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Krvr',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _authIvory,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          _isRegistering
                              ? 'Create your skier account'
                              : 'Sign in to Krvr',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _authMuted),
                        ),
                        const SizedBox(height: 26),
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          style: const TextStyle(color: _authIvory),
                          decoration: _decoration(
                            'Email',
                            Icons.email_outlined,
                          ),
                          validator: (value) {
                            final email = value?.trim() ?? '';
                            return email.contains('@')
                                ? null
                                : 'Enter a valid email address.';
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: true,
                          autofillHints: [
                            _isRegistering
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          style: const TextStyle(color: _authIvory),
                          decoration: _decoration(
                            'Password',
                            Icons.lock_outline,
                          ),
                          validator: (value) => (value?.length ?? 0) >= 6
                              ? null
                              : 'Password must be at least 6 characters.',
                        ),
                        if (_isRegistering) ...[
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _confirmPasswordController,
                            obscureText: true,
                            style: const TextStyle(color: _authIvory),
                            decoration: _decoration(
                              'Confirm password',
                              Icons.lock_reset_outlined,
                            ),
                            validator: (value) =>
                                value == _passwordController.text
                                ? null
                                : 'Passwords do not match.',
                          ),
                        ],
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 14),
                          Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: Color(0xFFF87171),
                              fontSize: 13,
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        FilledButton(
                          onPressed: _isSubmitting ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: _authGold,
                            foregroundColor: _authObsidian,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  _isRegistering ? 'Create account' : 'Sign in',
                                ),
                        ),
                        TextButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => setState(() {
                                  _isRegistering = !_isRegistering;
                                  _errorMessage = null;
                                }),
                          child: Text(
                            _isRegistering
                                ? 'Already have an account? Sign in'
                                : 'New to the mountain? Create account',
                            style: const TextStyle(color: _authBlue),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: _authMuted),
    prefixIcon: Icon(icon, color: _authBlue),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _authGold),
    ),
  );
}
