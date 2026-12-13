import 'package:financepilot/app/app.dart';
import 'package:financepilot/core/config/app_config.dart';
import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/router/app_router.dart';
import 'package:financepilot/features/accounts/presentation/controllers/accounts_providers.dart';
import 'package:financepilot/features/alerts/presentation/controllers/alert_providers.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/budgets/presentation/controllers/budget_providers.dart';
import 'package:financepilot/features/dashboard/presentation/controllers/dashboard_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/transactions/presentation/controllers/transactions_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_repository.dart';
import 'fake_alert_repository.dart';
import 'fake_auth_repository.dart';
import 'fake_budget_repository.dart';
import 'fake_dashboard_repository.dart';
import 'fake_household_repository.dart';
import 'fake_transaction_repository.dart';

const testConfig = AppConfig(
  flavor: Flavor.dev,
  supabaseUrl: '',
  supabasePublishableKey: '',
);

Future<void> pumpApp(
  WidgetTester tester,
  FakeAuthRepository auth, {
  Size size = const Size(400, 900),
  FakeHouseholdRepository? households,
  FakeAccountRepository? accounts,
  FakeTransactionRepository? transactions,
  FakeDashboardRepository? dashboard,
  FakeBudgetRepository? budgets,
  FakeAlertRepository? alerts,
  String? location,
  List<Override> extraOverrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Ambient loops (login backdrop, shimmer) stop with reduced motion, so
  // pumpAndSettle can settle.
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(testConfig),
        authRepositoryProvider.overrideWithValue(auth),
        householdRepositoryProvider.overrideWithValue(
          households ?? FakeHouseholdRepository(),
        ),
        accountRepositoryProvider.overrideWithValue(
          accounts ?? FakeAccountRepository(),
        ),
        transactionRepositoryProvider.overrideWithValue(
          transactions ?? FakeTransactionRepository(),
        ),
        dashboardRepositoryProvider.overrideWithValue(
          dashboard ?? FakeDashboardRepository(),
        ),
        budgetRepositoryProvider.overrideWithValue(
          budgets ?? FakeBudgetRepository(),
        ),
        alertRepositoryProvider.overrideWithValue(
          alerts ?? FakeAlertRepository(),
        ),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 30, 15)),
        ...extraOverrides,
      ],
      child: const FinancePilotApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (location != null) await goTo(tester, location);
}

/// Navigates the running app to [location].
Future<void> goTo(WidgetTester tester, String location) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(FinancePilotApp)),
  );
  container.read(appRouterProvider).go(location);
  await tester.pumpAndSettle();
}
