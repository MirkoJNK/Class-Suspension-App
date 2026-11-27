import 'package:flutter/material.dart';

import '../../services/auth_repository.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/soft_cloud.dart';
import '../../widgets/tactile_button.dart';
import '../../widgets/living_illustrations.dart' show readyReduceMotion;

enum AuthPage { login, register, resetPassword }

/// Shared route for Welcome, Completion and Settings. It never rebuilds the
/// caller's onboarding stage, and never owns or starts an audio player.
Future<StudentIdentity?> openStudentAuth(
  BuildContext context, {
  required StudentAuthRepository repository,
  AuthPage initialPage = AuthPage.login,
}) => Navigator.of(context).push<StudentIdentity>(PageRouteBuilder<StudentIdentity>(
  pageBuilder: (context, animation, secondaryAnimation) => AuthEntryScreen(
    repository: repository, initialPage: initialPage),
  transitionDuration: readyReduceMotion(context)
      ? Duration.zero : const Duration(milliseconds: 280),
  reverseTransitionDuration: readyReduceMotion(context)
      ? Duration.zero : const Duration(milliseconds: 230),
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
    FadeTransition(opacity: animation, child: SlideTransition(
      position: Tween<Offset>(begin: const Offset(.045, 0), end: Offset.zero)
        .animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
      child: child,
    )),
));

class AuthEntryScreen extends StatefulWidget {
  const AuthEntryScreen({super.key, required this.repository,
    this.initialPage = AuthPage.login});
  final StudentAuthRepository repository;
  final AuthPage initialPage;

  @override
  State<AuthEntryScreen> createState() => _AuthEntryScreenState();
}

class _AuthEntryScreenState extends State<AuthEntryScreen> {
  final _loginForm = GlobalKey<FormState>();
  final _registerForm = GlobalKey<FormState>();
  final _resetForm = GlobalKey<FormState>();
  final _loginEmail = TextEditingController();
  final _loginPassword = TextEditingController();
  final _registerEmail = TextEditingController();
  final _registerPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _resetEmail = TextEditingController();
  final List<AuthPage> _history = [];
  late AuthPage _page = widget.initialPage;
  bool _busy = false;
  bool _showLoginPassword = false;
  bool _showRegisterPassword = false;
  bool _showConfirmPassword = false;
  bool _resetSent = false;
  String? _error;

  @override
  void dispose() {
    _loginEmail.dispose();
    _loginPassword.dispose();
    _registerEmail.dispose();
    _registerPassword.dispose();
    _confirmPassword.dispose();
    _resetEmail.dispose();
    super.dispose();
  }

  void _go(AuthPage destination) {
    if (_busy || destination == _page) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _history.add(_page);
      _page = destination;
      _error = null;
      _resetSent = false;
    });
  }

  void _back() {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_history.isNotEmpty) {
      setState(() {
        _page = _history.removeLast();
        _error = null;
        _resetSent = false;
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  String? _validateEmail(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter your email address.';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  String? _validatePassword(String? value) =>
      (value == null || value.isEmpty) ? 'Enter your password.' : null;

  Future<void> _submit() async {
    if (_busy) return;
    final key = switch (_page) {
      AuthPage.login => _loginForm,
      AuthPage.register => _registerForm,
      AuthPage.resetPassword => _resetForm,
    };
    if (!(key.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { _busy = true; _error = null; });
    try {
      switch (_page) {
        case AuthPage.login:
          final user = await widget.repository.signIn(
            _loginEmail.text.trim(), _loginPassword.text);
          if (!mounted) return;
          Navigator.of(context).pop(user);
          return;
        case AuthPage.register:
          final user = await widget.repository.register(
            _registerEmail.text.trim(), _registerPassword.text);
          if (!mounted) return;
          Navigator.of(context).pop(user);
          return;
        case AuthPage.resetPassword:
          await widget.repository.sendPasswordReset(_resetEmail.text.trim());
          if (!mounted) return;
          setState(() => _resetSent = true);
          return;
      }
    } on AuthenticationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    if (_busy || !widget.repository.googleAvailable) return;
    setState(() { _busy = true; _error = null; });
    try {
      final user = await widget.repository.signInWithGoogle();
      if (mounted) Navigator.of(context).pop(user);
    } on AuthenticationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Google sign-in could not be completed.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _title => switch (_page) {
    AuthPage.login => 'Welcome back',
    AuthPage.register => 'Create your account',
    AuthPage.resetPassword => 'Reset password',
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy && _history.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy && _history.isNotEmpty) _back();
      },
      child: Scaffold(
        backgroundColor: ReadyColors.canvas,
        appBar: AppBar(
          backgroundColor: ReadyColors.canvas,
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: ReadyColors.ink),
            onPressed: _busy ? null : _back,
            tooltip: 'Back',
          ),
          title: Text('Ready to Go', style: readyHeading(19)),
          centerTitle: false,
        ),
        body: SafeArea(child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 510),
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 5, 24, 35),
            children: [
              Center(child: SoftCloud(width: 108,
                pauseMotion: readyReduceMotion(context))),
              const SizedBox(height: 16),
              Text(_title, style: readyHeading(30), textAlign: TextAlign.center),
              if (_page == AuthPage.resetPassword) ...[
                const SizedBox(height: 9),
                Text('Enter your email to reset your password.',
                  textAlign: TextAlign.center,
                  style: readyBody(14, color: ReadyColors.secondary)),
              ],
              const SizedBox(height: 28),
              AnimatedSwitcher(
                duration: readyReduceMotion(context)
                    ? Duration.zero : const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                // Do not retain an outgoing Form: rapid Login/Register/Back
                // would otherwise duplicate Form GlobalKeys in the element tree.
                layoutBuilder: (current, previous) =>
                    current ?? const SizedBox.shrink(),
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: KeyedSubtree(key: ValueKey(_page), child: switch (_page) {
                  AuthPage.login => _login(),
                  AuthPage.register => _register(),
                  AuthPage.resetPassword => _reset(),
                }),
              ),
            ],
          ),
        ))),
      ),
    );
  }

  Widget _field({required String label, required TextEditingController controller,
      String? Function(String?)? validator, bool obscured = false,
      VoidCallback? toggleVisibility, TextInputType? type,
      Iterable<String>? autofill, TextInputAction action = TextInputAction.next,
      void Function(String)? submitted}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: readyBody(14, weight: FontWeight.w800)),
      const SizedBox(height: 7),
      TextFormField(
        controller: controller,
        enabled: !_busy,
        obscureText: obscured,
        keyboardType: type,
        autofillHints: autofill,
        textInputAction: action,
        onFieldSubmitted: submitted,
        validator: validator,
        autocorrect: false,
        enableSuggestions: !obscured,
        decoration: InputDecoration(
          hintText: label == 'Email' ? 'you@example.com' : null,
          suffixIcon: toggleVisibility == null ? null : IconButton(
            tooltip: obscured ? 'Show $label' : 'Hide $label',
            onPressed: toggleVisibility,
            icon: Icon(obscured ? Icons.visibility_off_outlined :
              Icons.visibility_outlined, color: ReadyColors.secondary),
          ),
        ),
      ),
    ]);
  }

  Widget _errorMessage() => _error == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(bottom: 13),
          child: Semantics(liveRegion: true, child: Text(_error!,
            key: const ValueKey('authError'),
            style: readyBody(14, color: const Color(0xFFA32030)),
            textAlign: TextAlign.center)));

  Widget _login() => Form(key: _loginForm, child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _field(label: 'Email', controller: _loginEmail, validator: _validateEmail,
        type: TextInputType.emailAddress, autofill: const [AutofillHints.username]),
      const SizedBox(height: 19),
      _field(label: 'Password', controller: _loginPassword,
        validator: _validatePassword, obscured: !_showLoginPassword,
        toggleVisibility: () => setState(() => _showLoginPassword = !_showLoginPassword),
        autofill: const [AutofillHints.password], action: TextInputAction.done,
        submitted: (_) => _submit()),
      Align(alignment: Alignment.centerRight, child: TextButton(
        onPressed: _busy ? null : () => _go(AuthPage.resetPassword),
        child: Text('Forgot password?', style: readyBody(14,
          weight: FontWeight.w800, color: ReadyColors.deepBlue)))),
      const SizedBox(height: 13),
      _errorMessage(),
      TactileButton(label: 'Log in', busy: _busy,
        onPressed: _busy ? null : _submit),
      const SizedBox(height: 19),
      _googleButton(),
      const SizedBox(height: 23),
      _link('New here?', 'Create an account', () => _go(AuthPage.register)),
    ],
  ));

  Widget _register() => Form(key: _registerForm, child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _field(label: 'Email', controller: _registerEmail,
        validator: _validateEmail, type: TextInputType.emailAddress,
        autofill: const [AutofillHints.newUsername]),
      const SizedBox(height: 17),
      _field(label: 'Password', controller: _registerPassword,
        validator: _validatePassword, obscured: !_showRegisterPassword,
        toggleVisibility: () => setState(() => _showRegisterPassword = !_showRegisterPassword),
        autofill: const [AutofillHints.newPassword]),
      const SizedBox(height: 17),
      _field(label: 'Confirm password', controller: _confirmPassword,
        obscured: !_showConfirmPassword,
        toggleVisibility: () => setState(() => _showConfirmPassword = !_showConfirmPassword),
        validator: (value) {
          if (value == null || value.isEmpty) return 'Confirm your password.';
          if (value != _registerPassword.text) return 'Passwords do not match.';
          return null;
        },
        autofill: const [AutofillHints.newPassword],
        action: TextInputAction.done, submitted: (_) => _submit()),
      const SizedBox(height: 25),
      _errorMessage(),
      TactileButton(label: 'Create account', busy: _busy,
        onPressed: _busy ? null : _submit),
      const SizedBox(height: 19),
      _googleButton(),
      const SizedBox(height: 23),
      _link('Already have an account?', 'Log in', () => _go(AuthPage.login)),
    ],
  ));

  Widget _reset() => Form(key: _resetForm, child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_resetSent) ...[
        Text('If the email is eligible, check your inbox for a reset link.',
          textAlign: TextAlign.center, style: readyBody(15)),
        const SizedBox(height: 22),
      ] else ...[
        _field(label: 'Email', controller: _resetEmail, validator: _validateEmail,
          type: TextInputType.emailAddress,
          autofill: const [AutofillHints.email], action: TextInputAction.done,
          submitted: (_) => _submit()),
        const SizedBox(height: 25),
        _errorMessage(),
        TactileButton(label: 'Send reset email', busy: _busy,
          onPressed: _busy ? null : _submit),
        const SizedBox(height: 20),
      ],
      TextButton(onPressed: _busy ? null : _back,
        child: Text('Return to login', style: readyBody(14,
          color: ReadyColors.deepBlue, weight: FontWeight.w800))),
    ],
  ));

  Widget _googleButton() => Tooltip(
    message: widget.repository.googleAvailable
      ? 'Sign in with Google' : 'Google sign-in is not connected yet',
    child: OutlinedButton(
      onPressed: _busy || !widget.repository.googleAvailable ? null : _google,
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: ReadyColors.edge),
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Text('Continue with Google', style: readyBody(15,
        weight: FontWeight.w800,
        color: widget.repository.googleAvailable
            ? ReadyColors.ink : ReadyColors.secondary)),
    ),
  );

  Widget _link(String lead, String action, VoidCallback onTap) =>
    Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(lead, style: readyBody(14, color: ReadyColors.secondary)),
        TextButton(onPressed: _busy ? null : onTap,
          child: Text(action, style: readyBody(14, color: ReadyColors.deepBlue,
            weight: FontWeight.w800))),
      ],
    );
}
