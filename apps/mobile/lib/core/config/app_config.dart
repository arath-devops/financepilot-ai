import 'package:flutter/foundation.dart' show kIsWeb;

/// Runtime configuration injected at build time with
/// `--dart-define-from-file=config/<flavor>.json`.
///
/// Only public values live here. Secrets (OpenAI, Azure, service role) never
/// ship in the client; they stay in Supabase Edge Function secrets.
enum Flavor {
  dev,
  stg,
  prod;

  static Flavor parse(String value) => Flavor.values.firstWhere(
    (f) => f.name == value,
    orElse: () => Flavor.dev,
  );
}

class AppConfig {
  const new({
    required this.flavor,
    required this.supabaseUrl,
    required this.supabasePublishableKey,
    this.sentryDsn = '',
  });

  factory fromEnvironment() => AppConfig(
    flavor: Flavor.parse(
      const String.fromEnvironment('FLAVOR', defaultValue: 'dev'),
    ),
    supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
    supabasePublishableKey: const String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
    ),
    // Evaluates to '' at analysis time; the real value comes from dart-define.
    // ignore: avoid_redundant_argument_values
    sentryDsn: const String.fromEnvironment('SENTRY_DSN'),
  );

  final Flavor flavor;
  final String supabaseUrl;
  final String supabasePublishableKey;
  final String sentryDsn;

  bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
  bool get isProd => flavor == Flavor.prod;

  /// Where Supabase sends users back after OAuth, email confirmation or password reset.
  /// Web returns to the current origin; mobile uses the app's deep link.
  String get authRedirectUrl => kIsWeb ? Uri.base.origin : mobileAuthCallback;

  static const mobileAuthCallback = 'app.financepilot://login-callback';
}
