import 'dart:convert';

class SupabaseConfig {
  const SupabaseConfig({
    required this.url,
    required this.publishableKey,
    this.redirectUrl = 'io.bantaycare.app://auth-callback',
  });
  const SupabaseConfig.environment()
    : url = const String.fromEnvironment('SUPABASE_URL'),
      publishableKey = const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
      redirectUrl = const String.fromEnvironment(
        'SUPABASE_AUTH_REDIRECT_URL',
        defaultValue: 'io.bantaycare.app://auth-callback',
      );
  final String url;
  final String publishableKey;
  final String redirectUrl;

  String? get issue {
    if (url.isEmpty || publishableKey.isEmpty) {
      return 'Provide SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY using your configuration file.';
    }
    final uri = Uri.tryParse(url);
    final local = ['localhost', '127.0.0.1', '10.0.2.2'].contains(uri?.host);
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && !(local && uri.scheme == 'http'))) {
      return 'SUPABASE_URL must be an HTTPS project URL (HTTP is allowed only for local development).';
    }
    if (!publishableKey.startsWith('sb_publishable_')) {
      try {
        final parts = publishableKey.split('.');
        final claims = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
        );
        if (parts.length != 3 || claims['role'] != 'anon') {
          throw const FormatException();
        }
      } catch (_) {
        return 'Use a Supabase publishable key or legacy anon key. Secret and service-role keys are forbidden.';
      }
    }
    final redirect = Uri.tryParse(redirectUrl);
    if (redirect == null || !redirect.hasScheme || redirect.host.isEmpty) {
      return 'Provide a valid SUPABASE_AUTH_REDIRECT_URL and allow it in Supabase Auth.';
    }
    return null;
  }
}
