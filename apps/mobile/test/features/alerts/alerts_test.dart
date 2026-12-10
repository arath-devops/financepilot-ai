import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/alerts/domain/alert.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_account_repository.dart';
import '../../helpers/fake_alert_repository.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_budget_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(
  WidgetTester tester, {
  FakeAlertRepository? alerts,
  FakeBudgetRepository? budgets,
}) => pumpApp(
  tester,
  FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
  size: const Size(420, 3200),
  households: FakeHouseholdRepository(
    households: [FakeHouseholdRepository.home],
  ),
  accounts: FakeAccountRepository([
    FakeAccountRepository.build(
      id: 'a1',
      name: 'Nómina',
      type: AccountType.debit,
      balance: 12000,
    ),
  ]),
  alerts: alerts,
  budgets: budgets,
);

void main() {
  testWidgets('the bell counts unread alerts and opens the list', (
    tester,
  ) async {
    final alerts = FakeAlertRepository([
      FakeAlertRepository.build(),
      FakeAlertRepository.build(
        id: 'a2',
        severity: AlertSeverity.critical,
        title: 'Te pasaste del presupuesto de Supermercado',
      ),
      FakeAlertRepository.build(id: 'a3', title: 'Viejo', read: true),
    ]);
    await _pump(tester, alerts: alerts);

    expect(
      find.descendant(
        of: find.byKey(const Key('alerts-button')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('alerts-button')));
    await tester.pumpAndSettle();
    expect(
      find.text('Te pasaste del presupuesto de Supermercado'),
      findsOneWidget,
    );
    expect(find.textContaining(r'Has gastado $850.00'), findsWidgets);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);

    await tester.tap(find.byKey(const Key('alerts-read-all')));
    await tester.pumpAndSettle();
    expect(alerts.calls, ['read:all']);
    expect(find.byKey(const Key('alerts-read-all')), findsNothing);
  });

  testWidgets('an empty list reassures instead of looking broken', (
    tester,
  ) async {
    await _pump(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('alerts-button')),
        matching: find.byIcon(Icons.notifications_none),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('alerts-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Todo en orden'), findsOneWidget);
  });

  testWidgets('the dashboard shows the budgets closest to their limit', (
    tester,
  ) async {
    await _pump(
      tester,
      budgets: FakeBudgetRepository([
        for (final (i, slug) in ['a', 'b', 'c', 'd'].indexed)
          FakeBudgetRepository.build(id: 'b$i', slug: slug, name: 'Cat $slug'),
      ]),
    );
    final summary = find.byKey(const Key('dashboard-budgets'));
    await tester.ensureVisible(summary);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: summary, matching: find.textContaining('Cat ')),
      findsNWidgets(3),
    );
    await tester.tap(
      find.descendant(of: summary, matching: find.text('Ver todos')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Presupuestos'), findsWidgets);
    expect(find.byKey(const Key('budget-d')), findsOneWidget);
  });
}
