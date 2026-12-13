import 'dart:async';

import 'package:financepilot/app/app.dart';
import 'package:financepilot/core/config/app_config.dart';
import 'package:financepilot/core/config/config_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared startup for every flavor entrypoint.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();

  if (config.hasBackend) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabasePublishableKey,
    );
  } else {
    debugPrint('FinancePilot: no backend configured for ${config.flavor.name}');
  }

  final app = ProviderScope(
    overrides: [appConfigProvider.overrideWithValue(config)],
    child: const FinancePilotApp(),
  );
  if (config.sentryDsn.isEmpty) {
    runApp(app);
    return;
  }

  // Crash and error reporting. No PII: sendDefaultPii stays false.
  await SentryFlutter.init(
    (options) => options
      ..dsn = config.sentryDsn
      ..environment = config.flavor.name
      ..tracesSampleRate = 0.1,
    appRunner: () => runApp(app),
  );
}
