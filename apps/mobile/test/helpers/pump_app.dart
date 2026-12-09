import 'package:financepilot/app/app.dart';
import 'package:financepilot/core/config/app_config.dart';
import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth_repository.dart';

const testConfig = AppConfig(
  flavor: Flavor.dev,
  supabaseUrl: '',
  supabasePublishableKey: '',
);

Future<void> pumpApp(
  WidgetTester tester,
  FakeAuthRepository auth, {
  Size size = const Size(400, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(testConfig),
        authRepositoryProvider.overrideWithValue(auth),
      ],
      child: const FinancePilotApp(),
    ),
  );
  await tester.pumpAndSettle();
}
