import 'package:supabase_flutter/supabase_flutter.dart';

class AuthIdentity {
  const AuthIdentity(this.id, this.email);
  final String id;
  final String email;
}

class AuthNotice {
  const AuthNotice(this.identity, {this.recovery = false});
  final AuthIdentity? identity;
  final bool recovery;
}

abstract class AuthRepository {
  Stream<AuthNotice> get changes;
  Future<AuthIdentity?> restore();
  Future<AuthIdentity> login(String email, String password);

  /// Null means email confirmation is required, not a signed-in account.
  Future<AuthIdentity?> signup(
    String email,
    String password,
    String name,
    String role,
  );
  Future<void> resendConfirmation(String email);
  Future<void> resetPassword(String email);
  Future<void> updatePassword(String password);
  Future<void> logout();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this.client, this.redirectUrl);
  final SupabaseClient client;
  final String redirectUrl;
  AuthIdentity? _identity(User? user) =>
      user == null ? null : AuthIdentity(user.id, user.email ?? '');
  @override
  Stream<AuthNotice> get changes => client.auth.onAuthStateChange.map(
    (state) => AuthNotice(
      _identity(state.session?.user),
      recovery: state.event == AuthChangeEvent.passwordRecovery,
    ),
  );
  @override
  Future<AuthIdentity?> restore() async {
    if (client.auth.currentSession == null) return null;
    // Validate restored credentials with Auth instead of trusting a cached profile.
    return _identity((await client.auth.getUser()).user);
  }

  @override
  Future<AuthIdentity> login(String email, String password) async => _identity(
    (await client.auth.signInWithPassword(
      email: email,
      password: password,
    )).user,
  )!;
  @override
  Future<AuthIdentity?> signup(
    String email,
    String password,
    String name,
    String role,
  ) async {
    final response = await client.auth.signUp(
      email: email,
      password: password,
      data: {'display_name': name, 'role': role},
      emailRedirectTo: redirectUrl,
    );
    return response.session == null ? null : _identity(response.user);
  }

  @override
  Future<void> resendConfirmation(String email) => client.auth.resend(
    type: OtpType.signup,
    email: email,
    emailRedirectTo: redirectUrl,
  );
  @override
  Future<void> resetPassword(String email) =>
      client.auth.resetPasswordForEmail(email, redirectTo: redirectUrl);
  @override
  Future<void> updatePassword(String password) async {
    await client.auth.updateUser(UserAttributes(password: password));
  }

  @override
  Future<void> logout() => client.auth.signOut(scope: SignOutScope.local);
}

String authError(Object error) {
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' =>
        'Email or password is incorrect. Try again or reset your password.',
      'email_not_confirmed' => 'Confirm your email before signing in. You can resend the confirmation below.',
      'over_email_send_rate_limit' || 'over_request_rate_limit' =>
        'Too many requests. Wait a few minutes and try again.',
      'weak_password' =>
        'Choose a stronger password with at least 8 characters.',
      'otp_expired' || 'flow_state_expired' || 'flow_state_not_found' => 'This email link is expired or was opened on another device. Request a new link and open it on this device.',
      _ =>
        'Authentication failed. Check your connection and details, then try again. ${error.message}',
    };
  }
  return 'Could not reach authentication. Check your connection and try again.';
}
