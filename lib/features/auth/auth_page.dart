import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design_tokens.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_field_hints.dart';
import '../../shared/widgets/care_page.dart';
import 'auth_controller.dart';
import 'auth_welcome_page.dart';
import 'widgets/auth_hero.dart';

enum AuthPageMode { welcome, login, signup, forgot, confirmation, recovery }

class AuthPage extends StatefulWidget {
  const AuthPage({super.key, required this.controller, this.recovery = false});
  final AuthController controller;
  final bool recovery;
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  var _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _name = TextEditingController();
  final _scroll = ScrollController(keepScrollOffset: false);
  late AuthPageMode _mode;
  String? _role;
  String? _message;
  bool _showPassword = false;
  bool _showConfirmation = false;
  @override
  void initState() {
    super.initState();
    _mode = widget.recovery ? AuthPageMode.recovery : AuthPageMode.welcome;
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final c in [_email, _password, _confirm, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  void _switch(AuthPageMode mode) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _mode = mode;
      _message = null;
      _password.clear();
      _confirm.clear();
      _form = GlobalKey<FormState>();
      widget.controller.error = null;
      _showPassword = false;
      _showConfirmation = false;
    });
  }

  void _back() {
    if (widget.controller.busy) return;
    _switch(
      _mode == AuthPageMode.login || _mode == AuthPageMode.signup
          ? AuthPageMode.welcome
          : AuthPageMode.login,
    );
  }

  Future<void> _submit() async {
    if (widget.controller.busy) return;
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      await Scrollable.ensureVisible(
        invalid.first.context,
        alignment: .1,
        duration: CareMotion.duration(context),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    final controller = widget.controller;
    switch (_mode) {
      case AuthPageMode.welcome:
        return;
      case AuthPageMode.login:
        await controller.login(_email.text, _password.text);
      case AuthPageMode.signup:
        final success = await controller.signup(
          _email.text,
          _password.text,
          _name.text,
          _role!,
        );
        if (mounted && success && controller.identity == null) {
          _switch(AuthPageMode.confirmation);
        }
      case AuthPageMode.forgot:
        final success = await controller.perform(
          () => controller.repository.resetPassword(_email.text.trim()),
        );
        if (mounted && success) {
          setState(
            () => _message = 'If this email has an account, a password reset link has been sent. Open it on this device.',
          );
        }
      case AuthPageMode.confirmation:
        final success = await controller.perform(
          () => controller.repository.resendConfirmation(_email.text.trim()),
        );
        if (mounted && success) {
          setState(
            () => _message =
                'Confirmation requested. Check your inbox and spam folder.',
          );
        }
      case AuthPageMode.recovery:
        await controller.updatePassword(_password.text);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      if (_mode == AuthPageMode.welcome) {
        return AuthWelcomePage(
          onGetStarted: () => _switch(AuthPageMode.signup),
          onLogIn: () => _switch(AuthPageMode.login),
        );
      }
      final busy = widget.controller.busy;
      final signup = _mode == AuthPageMode.signup;
      final recovery = _mode == AuthPageMode.recovery;
      final confirmation = _mode == AuthPageMode.confirmation;
      final photoForm = _mode == AuthPageMode.login || signup;
      final title = switch (_mode) {
        AuthPageMode.welcome => 'BantayCare',
        AuthPageMode.login => 'Welcome back',
        AuthPageMode.signup => 'Create your account',
        AuthPageMode.forgot => 'Reset your password',
        AuthPageMode.confirmation => 'Check your email',
        AuthPageMode.recovery => 'Choose a new password',
      };
      final children = <Widget>[
        if (!photoForm) ...[
          const Icon(Icons.volunteer_activism_outlined, size: 48),
          const SizedBox(height: 20),
        ] else ...[
          const Text(
            'BantayCare',
            style: TextStyle(
              color: CareTokens.teal,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Semantics(
          header: true,
          child: Text(
            title,
            style: photoForm
                ? const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.6,
                    height: 1.15,
                  )
                : Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          confirmation
              ? 'Open the confirmation link on this device, then sign in. No care records are accessible until you join or create a circle.'
              : recovery
              ? 'Use at least 8 characters. Save your password to continue.'
              : photoForm
              ? signup
                    ? 'Join the people who share your care.'
                    : 'Sign in to keep care connected.'
              : 'Enter your account email. We’ll send you a link to reset your password.',
          style: photoForm
              ? const TextStyle(color: CareTokens.muted, fontSize: 14)
              : null,
        ),
        const SizedBox(height: 24),
        if (widget.controller.cacheWarning != null) ...[
          CareEmptyState(
            title: 'Offline storage unavailable',
            message: widget.controller.cacheWarning!,
          ),
          const SizedBox(height: 16),
        ],
        if (widget.controller.error != null) ...[
          CareFeedback(widget.controller.error!),
          const SizedBox(height: 16),
        ],
        if (_message != null) ...[
          CareFeedback(_message!, tone: CareTone.success),
          const SizedBox(height: 16),
        ],
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (signup) ...[
                  TextFormField(
                    key: const ValueKey('auth-name'),
                    controller: _name,
                    enabled: !busy,
                    maxLength: 100,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Display name',
                      hintText: CareFieldHints.displayName,
                    ),
                    autofillHints: const [AutofillHints.name],
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Enter your display name.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    isDense: false,
                    itemHeight: null,
                    key: const ValueKey('auth-role'),
                    initialValue: _role,
                    decoration: const InputDecoration(labelText: 'Your role'),
                    hint: const Text('Choose your role'),
                    items: const [
                      DropdownMenuItem(
                        value: 'patient',
                        child: Text('Patient'),
                      ),
                      DropdownMenuItem(
                        value: 'caregiver',
                        child: Text('Caregiver'),
                      ),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() => _role = value),
                    validator: (v) =>
                        v == null ? 'Choose patient or caregiver.' : null,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Patients create their own circle. Caregivers need an invitation. A role alone does not provide access.',
                    style: TextStyle(color: CareTokens.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                ],
                if (!recovery) ...[
                  TextFormField(
                    key: const ValueKey('auth-email'),
                    controller: _email,
                    enabled: !busy,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    textInputAction:
                        confirmation || _mode == AuthPageMode.forgot
                        ? TextInputAction.done
                        : TextInputAction.next,
                    onFieldSubmitted:
                        confirmation || _mode == AuthPageMode.forgot
                        ? (_) => _submit()
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      hintText: CareFieldHints.email,
                    ),
                    validator: (v) =>
                        v == null ||
                            !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                .hasMatch(v.trim())
                        ? 'Enter a valid email address.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                ],
                if (_mode == AuthPageMode.login || signup || recovery) ...[
                  TextFormField(
                    key: const ValueKey('auth-password'),
                    controller: _password,
                    enabled: !busy,
                    obscureText: !_showPassword,
                    keyboardType: TextInputType.visiblePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: signup || recovery
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onFieldSubmitted: signup || recovery
                        ? null
                        : (_) => _submit(),
                    autofillHints: [
                      signup || recovery
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    decoration: InputDecoration(
                      labelText: 'Password',
                      hintText: signup || recovery
                          ? CareFieldHints.newPassword
                          : CareFieldHints.password,
                      suffixIcon: IconButton(
                        tooltip: _showPassword
                            ? 'Hide password'
                            : 'Show password',
                        onPressed: busy
                            ? null
                            : () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                        ),
                      ),
                    ),
                    validator: (v) => v == null || v.isEmpty
                        ? 'Enter your password.'
                        : (signup || recovery) && v.length < 8
                        ? 'Use at least 8 characters.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                ],
                if (signup || recovery) ...[
                  TextFormField(
                    key: const ValueKey('auth-confirm-password'),
                    controller: _confirm,
                    enabled: !busy,
                    obscureText: !_showConfirmation,
                    keyboardType: TextInputType.visiblePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.newPassword],
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Confirm password',
                      hintText: CareFieldHints.confirmPassword,
                      suffixIcon: IconButton(
                        tooltip: _showConfirmation
                            ? 'Hide password confirmation'
                            : 'Show password confirmation',
                        onPressed: busy
                            ? null
                            : () => setState(
                                () => _showConfirmation = !_showConfirmation,
                              ),
                        icon: Icon(
                          _showConfirmation
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                        ),
                      ),
                    ),
                    validator: (v) =>
                        v != _password.text ? 'Passwords must match.' : null,
                  ),
                  const SizedBox(height: 16),
                ],
                if (_mode == AuthPageMode.login)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: busy
                          ? null
                          : () => _switch(AuthPageMode.forgot),
                      child: const Text('Forgot password?'),
                    ),
                  ),
                if (busy) ...[
                  Semantics(
                    label: 'Authentication in progress',
                    liveRegion: true,
                    child: LinearProgressIndicator(
                      value: CareMotion.reduced(context) ? 0.5 : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  key: const ValueKey('auth-submit'),
                  style: photoForm
                      ? FilledButton.styleFrom(minimumSize: const Size(48, 52))
                      : null,
                  onPressed: busy ? null : _submit,
                  child: Text(
                    busy
                        ? 'Please wait…'
                        : switch (_mode) {
                            AuthPageMode.welcome => 'Get started',
                            AuthPageMode.login => 'Sign in',
                            AuthPageMode.signup => 'Create account',
                            AuthPageMode.forgot => 'Send reset link',
                            AuthPageMode.confirmation => 'Resend confirmation',
                            AuthPageMode.recovery => 'Save new password',
                          },
                  ),
                ),
                if (!recovery) ...[
                  if (_mode == AuthPageMode.login) ...[
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => _switch(AuthPageMode.signup),
                      child: const Text('Create an account'),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => _switch(AuthPageMode.confirmation),
                      child: const Text('Resend email confirmation'),
                    ),
                  ] else
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => _switch(AuthPageMode.login),
                      child: const Text('Back to sign in'),
                    ),
                ] else
                  TextButton(
                    onPressed: busy ? null : widget.controller.logout,
                    child: const Text('Cancel and sign out'),
                  ),
              ],
            ),
          ),
        ),
      ];
      final Widget page;
      if (photoForm) {
        page = AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark,
          child: Scaffold(
            backgroundColor: Colors.white,
            body: SingleChildScrollView(
              key: ValueKey(_mode),
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuthPhotoHeader(onBack: busy ? null : _back),
                      SafeArea(
                        top: false,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                24,
                                24,
                                28,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: children,
                              ),
                            ),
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
      } else {
        page = Scaffold(
          appBar: AppBar(title: const Text('BantayCare')),
          body: SafeArea(child: CarePage(children: children)),
        );
      }
      return PopScope<Object?>(
        canPop: recovery,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: page,
      );
    },
  );
}
