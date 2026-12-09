import 'dart:async';

import 'package:financepilot/app/app.dart';
import 'package:financepilot/core/config/app_config.dart';
import 'package:financepilot/core/config/config_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared startup for every flavor entrypoint.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    // Sentry / Crashlytics reporting is wired in phase 16.
  };

  if (config.hasBackend) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabasePublishableKey,
    );
  } else {
    debugPrint('FinancePilot: no backend configured for ${config.flavor.name}');
  }

  runApp(
    ProviderScope(
      overrides: [appConfigProvider.overrideWithValue(config)],
      child: const FinancePilotApp(),
    ),
  );
}
