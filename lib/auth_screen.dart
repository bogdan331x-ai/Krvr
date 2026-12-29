import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'services/google_auth_service.dart';
import 'services/password_reset.dart';
import 'theme/space_theme.dart';
import 'widgets/legal_document_sheet.dart';

const _authObsidian = SpacePalette.background;
const _authSlate = SpacePalette.surface;
const _authIvory = SpacePalette.text;
const _authMuted = SpacePalette.muted;
const _authGold = SpacePalette.orange;
const _authOrangeLight = SpacePalette.orangeLight;
const _authOrangeDeep = SpacePalette.orangeDeep;
const _authBlue = SpacePalette.blue;

String _authMessageFor(String code) => switch (code) {
  'email-already-in-use' => 'An account already uses this email.',
  'invalid-email' => 'Enter a valid email address.',
  'weak-password' => 'Choose a password with at least 6 characters.',
  'user-not-found' ||
  'wrong-password' ||
  'invalid-credential' => 'Email or password is incorrect.',
  'too-many-requests' => 'Too many attempts. Try again shortly.',
  'network-request-failed' => 'Check your internet connection and try again.',
  'account-exists-with-different-credential' =>
    'This email is registered with a different sign-in method.',
  'google-misconfigured' =>
    'Google Sign-In is not configured for this build. Please contact support.',
  'google-missing-token' ||
  'google-sign-in-failed' => 'Google sign-in failed. Please try again.',
  'popup-closed-by-user' ||
  'canceled' ||
  'web-context-canceled' => 'Sign-in was cancelled.',
  _ => 'Authentication failed. Please try again.',
};

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.auth});

  final FirebaseAuth? auth;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with TickerProviderStateMixin {
  static const _titleFirstLine = 'Welcome to';
  static const _titleSecondLine = 'Krvr';
  static const _title = '$_titleFirstLine $_titleSecondLine';

  late final AnimationController _titleController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  late final AnimationController _taglineController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  bool _googleBusy = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _titleController.addStatusListener((status) {
      if (status == AnimationStatus.completed) _taglineController.forward();
    });
    _titleController.forward();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _taglineController.dispose();
    super.dispose();
  }

  Future<void> _signInWithGoogle() async {
    if (_googleBusy) return;
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const _GoogleConsentSheet(),
    );
    if (!mounted || accepted != true || _googleBusy) return;
    setState(() {
      _googleBusy = true;
      _errorMessage = null;
    });
    try {
      // A cancelled flow returns false and intentionally shows no error.
      await GoogleAuthService.signIn();
    } on FirebaseAuthException catch (error) {
      if (mounted) setState(() => _errorMessage = _authMessageFor(error.code));
    } on Object {
      if (mounted) {
        setState(() => _errorMessage = _authMessageFor('unknown'));
      }
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  void _openEmailFlow() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _EmailFlowSheet(auth: widget.auth),
    );
  }

  Widget _animatedTitle() {
    final letters = _title.length;
    return AnimatedBuilder(
      animation: _titleController,
      builder: (context, _) => Semantics(
        label: _title,
        child: ExcludeSemantics(
          child: Column(
            key: const ValueKey('auth-title'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _titleLine(0, _titleFirstLine.length, letters),
              _titleLine(_titleFirstLine.length + 1, letters, letters),
            ],
          ),
        ),
      ),
    );
  }

  Widget _titleLine(int start, int end, int letters) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      key: ValueKey('auth-title-line-$start'),
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = start; i < end; i++)
          if (_title[i] == ' ')
            const SizedBox(width: 12)
          else
            _letter(i, letters),
      ],
    ),
  );

  Widget _letter(int index, int count) {
    final start = index / count * 0.7;
    final t = Curves.easeOutCubic.transform(
      Interval(start, start + 0.3).transform(_titleController.value),
    );
    return Opacity(
      opacity: t,
      child: Transform.translate(
        offset: Offset(0, (1 - t) * 14),
        child: Text(
          _title[index],
          textAlign: TextAlign.center,
          style: TextStyle(
            color: index > _titleFirstLine.length
                ? _authOrangeLight
                : _authIvory,
            fontSize: 36,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.3,
            fontFamily: krvrDisplayFontFamily,
          ),
        ),
      ),
    );
  }

  Widget _animatedTagline() => AnimatedBuilder(
    animation: _taglineController,
    child: const Text(
      'Track every run. Own the mountain.',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: _authMuted,
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.4,
      ),
    ),
    builder: (context, child) {
      final progress = Curves.easeOutCubic.transform(_taglineController.value);
      return Opacity(
        key: const ValueKey('auth-tagline-opacity'),
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, (1 - progress) * 10),
          child: child,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _authObsidian,
      body: SpaceBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0, constraints.maxHeight - 56),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Column(
                              children: [
                                _animatedTitle(),
                                const SizedBox(height: 10),
                                _animatedTagline(),
                                const SizedBox(height: 24),
                                SizedBox(
                                  height: (constraints.maxHeight * 0.35).clamp(
                                    120.0,
                                    260.0,
                                  ),
                                  width: double.infinity,
                                  child: OverflowBox(
                                    minWidth: constraints.maxWidth,
                                    maxWidth: constraints.maxWidth,
                                    child: const RepaintBoundary(
                                      child: _AnimatedMountainSketch(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 28),
                              ],
                            ),
                            Column(
                              children: [
                                if (_errorMessage != null)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Text(
                                      _errorMessage!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Color(0xFFF87171),
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                const LegalAgreementText(
                                  prefix: 'By continuing, you agree to ',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _authMuted,
                                    fontSize: 11,
                                    height: 1.4,
                                  ),
                                  linkStyle: TextStyle(
                                    color: _authOrangeLight,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _PressableButton(
                                  label: 'Sign in / Create account',
                                  icon: Icons.mail_outline,
                                  filled: true,
                                  onPressed: _googleBusy
                                      ? null
                                      : _openEmailFlow,
                                ),
                                const SizedBox(height: 12),
                                _PressableButton(
                                  label: 'Google',
                                  icon: Icons.account_circle_outlined,
                                  busy: _googleBusy,
                                  onPressed: _googleBusy
                                      ? null
                                      : _signInWithGoogle,
                                ),
                              ],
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
      ),
    );
  }
}

class _PressableButton extends StatefulWidget {
  const _PressableButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.filled = false,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool filled;
  final bool busy;

  @override
  State<_PressableButton> createState() => _PressableButtonState();
}

class _PressableButtonState extends State<_PressableButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final foreground = widget.filled ? _authObsidian : _authIvory;
    return AnimatedScale(
      scale: _pressed ? 0.96 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: widget.filled
              ? const LinearGradient(
                  colors: [_authOrangeLight, _authGold, _authOrangeDeep],
                )
              : null,
          color: widget.filled ? null : _authSlate.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _authOrangeLight.withValues(
              alpha: widget.filled ? 0.4 : 0.2,
            ),
          ),
          boxShadow: widget.filled
              ? [
                  BoxShadow(
                    color: _authGold.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: _setPressed,
            splashColor: _authOrangeLight.withValues(alpha: 0.25),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 58),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Center(
                  child: widget.busy
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: foreground,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(widget.icon, color: foreground, size: 20),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                widget.label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: foreground,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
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
    );
  }
}

enum _EmailStep { email, choose, signIn, create }

class _GoogleConsentSheet extends StatefulWidget {
  const _GoogleConsentSheet();

  @override
  State<_GoogleConsentSheet> createState() => _GoogleConsentSheetState();
}

class _GoogleConsentSheetState extends State<_GoogleConsentSheet> {
  final _formKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
    decoration: const BoxDecoration(
      color: _authSlate,
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      border: Border(top: BorderSide(color: SpacePalette.border)),
    ),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Continue with Google',
                style: TextStyle(
                  color: _authIvory,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              LegalConsentField(),
              const SizedBox(height: 16),
              _PressableButton(
                label: 'Continue with Google',
                icon: Icons.account_circle_outlined,
                filled: true,
                onPressed: () {
                  if (_formKey.currentState!.validate()) {
                    Navigator.of(context).pop(true);
                  }
                },
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _EmailFlowSheet extends StatefulWidget {
  const _EmailFlowSheet({this.auth});

  final FirebaseAuth? auth;

  @override
  State<_EmailFlowSheet> createState() => _EmailFlowSheetState();
}

class _EmailFlowSheetState extends State<_EmailFlowSheet> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  _EmailStep _step = _EmailStep.email;
  bool _isSubmitting = false;
  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _continueWithEmail() {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _step = _EmailStep.choose;
      _errorMessage = null;
      _infoMessage = null;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    final auth = widget.auth ?? FirebaseAuth.instance;
    final email = _emailController.text.trim();
    try {
      if (_step == _EmailStep.create) {
        await auth.createUserWithEmailAndPassword(
          email: email,
          password: _passwordController.text,
        );
      } else {
        await auth.signInWithEmailAndPassword(
          email: email,
          password: _passwordController.text,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        if (_step == _EmailStep.signIn &&
            (error.code == 'user-not-found' ||
                error.code == 'invalid-credential')) {
          _step = _EmailStep.create;
          _passwordController.clear();
          _confirmPasswordController.clear();
          _infoMessage = error.code == 'user-not-found'
              ? 'No account was found for this email. You can create one.'
              : "We couldn't sign you in. Create an account if you're new, "
                    'or return to Sign in to retry your password.';
        } else {
          if (error.code == 'email-already-in-use') _step = _EmailStep.signIn;
          _errorMessage = _authMessageFor(error.code);
        }
        _isSubmitting = false;
      });
    }
  }

  void _goTo(_EmailStep step) => setState(() {
    _step = step;
    _errorMessage = null;
    _infoMessage = null;
    _passwordController.clear();
    _confirmPasswordController.clear();
  });

  // user-not-found gets the same neutral reply as success so the form does not
  // reveal which emails have accounts.
  Future<void> _sendPasswordReset() async {
    final email = _emailController.text.trim();
    if (!email.contains('@')) {
      setState(() {
        _infoMessage = null;
        _errorMessage = _authMessageFor('invalid-email');
      });
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    String? error;
    try {
      await (widget.auth ?? FirebaseAuth.instance).sendPasswordResetEmail(
        email: email,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code != 'user-not-found') error = passwordResetErrorMessage(e.code);
    } on Object {
      error = passwordResetErrorMessage('unknown');
    }
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _errorMessage = error;
      if (error == null) {
        _infoMessage =
            'If an account exists for $email, a reset link is on its way. '
            'Check your inbox and spam folder.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isEmail = _step == _EmailStep.email;
    final isChoice = _step == _EmailStep.choose;
    final isCreate = _step == _EmailStep.create;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
        decoration: const BoxDecoration(
          color: _authSlate,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: SpacePalette.border)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    isEmail
                        ? 'Sign in / Create account'
                        : isChoice
                        ? 'Choose how to continue'
                        : isCreate
                        ? 'Create your skier account'
                        : 'Welcome back',
                    style: const TextStyle(
                      color: _authIvory,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _emailController,
                    enabled: isEmail && !_isSubmitting,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    style: const TextStyle(
                      color: _authIvory,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: _decoration('Email', Icons.email_outlined),
                    validator: (value) => (value?.trim() ?? '').contains('@')
                        ? null
                        : 'Enter a valid email address.',
                  ),
                  if (isChoice) ...[
                    const SizedBox(height: 14),
                    const Text(
                      "We can't confirm whether this email has an account. "
                      'Choose Sign in or Create account.',
                      style: TextStyle(color: _authMuted, fontSize: 13),
                    ),
                  ],
                  if (!isEmail && !isChoice) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: !_passwordVisible,
                      autofocus: true,
                      autofillHints: [
                        isCreate
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      style: const TextStyle(
                        color: _authIvory,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: _decoration(
                        'Password',
                        Icons.lock_outline,
                        suffix: IconButton(
                          tooltip: _passwordVisible
                              ? 'Hide password'
                              : 'Show password',
                          onPressed: () => setState(
                            () => _passwordVisible = !_passwordVisible,
                          ),
                          icon: Icon(
                            _passwordVisible
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: _authMuted,
                            semanticLabel: _passwordVisible
                                ? 'Hide password'
                                : 'Show password',
                          ),
                        ),
                      ),
                      validator: (value) => (value?.length ?? 0) >= 6
                          ? null
                          : 'Password must be at least 6 characters.',
                    ),
                  ],
                  if (isCreate) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: !_confirmPasswordVisible,
                      style: const TextStyle(
                        color: _authIvory,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: _decoration(
                        'Confirm password',
                        Icons.lock_reset_outlined,
                        suffix: IconButton(
                          tooltip: _confirmPasswordVisible
                              ? 'Hide confirm password'
                              : 'Show confirm password',
                          onPressed: () => setState(
                            () => _confirmPasswordVisible =
                                !_confirmPasswordVisible,
                          ),
                          icon: Icon(
                            _confirmPasswordVisible
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: _authMuted,
                            semanticLabel: _confirmPasswordVisible
                                ? 'Hide confirm password'
                                : 'Show confirm password',
                          ),
                        ),
                      ),
                      validator: (value) => value == _passwordController.text
                          ? null
                          : 'Passwords do not match.',
                    ),
                    const SizedBox(height: 14),
                    LegalConsentField(enabled: !_isSubmitting),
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
                  if (_infoMessage != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _infoMessage!,
                      style: const TextStyle(color: _authBlue, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (isChoice) ...[
                    _PressableButton(
                      label: 'Sign in',
                      icon: Icons.lock_open,
                      filled: true,
                      onPressed: () => _goTo(_EmailStep.signIn),
                    ),
                    const SizedBox(height: 12),
                    _PressableButton(
                      label: 'Create account',
                      icon: Icons.person_add_outlined,
                      onPressed: () => _goTo(_EmailStep.create),
                    ),
                  ] else
                    _PressableButton(
                      label: isEmail
                          ? 'Continue'
                          : isCreate
                          ? 'Create account'
                          : 'Sign in',
                      icon: isEmail ? Icons.arrow_forward : Icons.lock_open,
                      filled: true,
                      busy: _isSubmitting,
                      onPressed: _isSubmitting
                          ? null
                          : (isEmail ? _continueWithEmail : _submit),
                    ),
                  if (_step == _EmailStep.signIn)
                    TextButton(
                      onPressed: _isSubmitting ? null : _sendPasswordReset,
                      child: const Text(
                        'Forgot password?',
                        style: TextStyle(
                          color: _authOrangeLight,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (!isEmail && !isChoice)
                    TextButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => _goTo(
                              isCreate ? _EmailStep.signIn : _EmailStep.create,
                            ),
                      child: Text(
                        isCreate
                            ? 'Already have an account? Sign in'
                            : 'No account yet? Create one',
                        style: const TextStyle(
                          color: _authOrangeLight,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (!isEmail)
                    TextButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => _goTo(_EmailStep.email),
                      child: const Text(
                        'Use a different email',
                        style: TextStyle(
                          color: _authMuted,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) =>
      InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          color: _authMuted,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
        prefixIcon: Icon(icon, color: _authOrangeLight),
        suffixIcon: suffix,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: _authOrangeLight.withValues(alpha: 0.28),
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _authGold, width: 1.5),
        ),
      );
}

class _AnimatedMountainSketch extends StatefulWidget {
  const _AnimatedMountainSketch();

  @override
  State<_AnimatedMountainSketch> createState() =>
      _AnimatedMountainSketchState();
}

class _AnimatedMountainSketchState extends State<_AnimatedMountainSketch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
    value: 0.25,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
      _animation.value = 0.25;
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MountainSketchPainter(_animation),
    child: const SizedBox.expand(),
  );
}

class _MountainSketchPainter extends CustomPainter {
  _MountainSketchPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final movement = math.sin(animation.value * math.pi * 2);
    final sun = Offset(w * 0.53, h * 0.37);
    final radius = math.min(w * 0.16, h * 0.31);
    final glowRadius = radius * 1.45;
    canvas.drawCircle(
      sun,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _authGold.withValues(alpha: 0.13 + movement * 0.025),
            _authGold.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: sun, radius: glowRadius)),
    );
    canvas.drawCircle(
      sun,
      radius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _authOrangeLight.withValues(alpha: 0.68 + movement * 0.04),
            _authOrangeDeep.withValues(alpha: 0.34 + movement * 0.03),
            _authOrangeDeep.withValues(alpha: 0.08),
          ],
        ).createShader(Rect.fromCircle(center: sun, radius: radius)),
    );
    canvas.drawCircle(
      sun,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = _authOrangeLight.withValues(alpha: 0.42 + movement * 0.04),
    );

    canvas.save();
    canvas.translate(0, movement * 1.2);
    final distantRidge = Path()
      ..moveTo(-w * 0.04, h * 0.7)
      ..lineTo(w * 0.12, h * 0.39)
      ..lineTo(w * 0.23, h * 0.55)
      ..lineTo(w * 0.4, h * 0.23)
      ..lineTo(w * 0.59, h * 0.61)
      ..lineTo(w * 0.77, h * 0.37)
      ..lineTo(w * 1.04, h * 0.7);
    _drawRidge(canvas, size, distantRidge, const Color(0xFF34445A), 0.35);
    canvas.restore();

    canvas.save();
    canvas.translate(0, -movement * 1.5);
    final foregroundRidge = Path()
      ..moveTo(-w * 0.04, h * 0.85)
      ..lineTo(w * 0.14, h * 0.57)
      ..lineTo(w * 0.24, h * 0.68)
      ..lineTo(w * 0.43, h * 0.29)
      ..lineTo(w * 0.52, h * 0.46)
      ..lineTo(w * 0.61, h * 0.37)
      ..lineTo(w * 0.78, h * 0.71)
      ..lineTo(w * 0.88, h * 0.55)
      ..lineTo(w * 1.04, h * 0.8);
    final mountain = _drawRidge(
      canvas,
      size,
      foregroundRidge,
      const Color(0xFF243247),
      0.67,
    );
    canvas.save();
    canvas.clipPath(mountain);
    final contourPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..strokeCap = StrokeCap.round
      ..color = _authIvory.withValues(alpha: 0.22);
    for (var i = 0; i < 7; i++) {
      final offset = i * h * 0.045;
      final contours = Path()
        ..moveTo(-w * 0.05, h * 0.85 + offset)
        ..quadraticBezierTo(
          w * 0.14,
          h * 0.73 + offset,
          w * 0.25,
          h * 0.77 + offset,
        )
        ..quadraticBezierTo(
          w * 0.34,
          h * 0.79 + offset,
          w * 0.43,
          h * 0.6 + offset,
        )
        ..moveTo(w * 0.48, h * 0.49 + offset)
        ..quadraticBezierTo(
          w * 0.57,
          h * 0.66 + offset,
          w * 0.7,
          h * 0.7 + offset,
        )
        ..quadraticBezierTo(
          w * 0.85,
          h * 0.74 + offset,
          w * 1.05,
          h * 0.88 + offset,
        );
      canvas.drawPath(contours, contourPaint);
    }
    canvas.restore();

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _authBlue.withValues(alpha: 0.42);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.43, h * 0.29)
        ..lineTo(w * 0.4, h * 0.48)
        ..lineTo(w * 0.34, h * 0.6)
        ..moveTo(w * 0.61, h * 0.37)
        ..lineTo(w * 0.59, h * 0.51)
        ..lineTo(w * 0.65, h * 0.62)
        ..moveTo(w * 0.14, h * 0.57)
        ..lineTo(w * 0.18, h * 0.7)
        ..moveTo(w * 0.88, h * 0.55)
        ..lineTo(w * 0.85, h * 0.69),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.37, h * 0.41)
        ..lineTo(w * 0.43, h * 0.29)
        ..lineTo(w * 0.49, h * 0.4)
        ..moveTo(w * 0.84, h * 0.61)
        ..lineTo(w * 0.88, h * 0.55),
      line
        ..strokeWidth = 1.1
        ..color = _authOrangeLight.withValues(alpha: 0.72),
    );
    canvas.restore();
  }

  Path _drawRidge(
    Canvas canvas,
    Size size,
    Path ridge,
    Color color,
    double opacity,
  ) {
    final mountain = Path.from(ridge)
      ..lineTo(size.width * 1.04, size.height * 1.08)
      ..lineTo(-size.width * 0.04, size.height * 1.08)
      ..close();
    canvas.drawPath(
      mountain,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: opacity),
            _authObsidian.withValues(alpha: opacity * 0.7),
            _authObsidian.withValues(alpha: 0),
          ],
          stops: const [0, 0.65, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      ridge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = _authIvory.withValues(alpha: opacity * 0.75),
    );
    return mountain;
  }

  @override
  bool shouldRepaint(covariant _MountainSketchPainter oldDelegate) =>
      oldDelegate.animation != animation;
}
