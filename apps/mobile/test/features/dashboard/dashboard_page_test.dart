import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/dashboard/domain/dashboard.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_account_repository.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_dashboard_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

Future<FakeDashboardRepository> _pump(WidgetTester tester, {Size? size}) async {
  final dashboard = FakeDashboardRepository();
  await pumpApp(
    tester,
    FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
    size: size ?? const Size(420, 2600),
    households: FakeHouseholdRepository(
      households: [FakeHouseholdRepository.home],
      members: const [
        HouseholdMember(
          userId: 'u1',
          role: HouseholdRole.owner,
          relationship: Relationship.self,
          firstName: 'Ana',
        ),
        HouseholdMember(
          userId: 'beto',
          role: HouseholdRole.member,
          relationship: Relationship.spouse,
          firstName: 'Beto',
        ),
      ],
    ),
    accounts: FakeAccountRepository([
      FakeAccountRepository.build(
        id: 'a1',
        name: 'Nómina',
        type: AccountType.debit,
        balance: 12000,
      ),
    ]),
    dashboard: dashboard,
  );
  return dashboard;
}

String _kpi(WidgetTester tester, String key) => tester
    .widgetList<Text>(
      find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
    )
    .map((t) => t.data)
    .join(' | ');

void main() {
  testWidgets('shows the 8 KPIs with the reference figures', (tester) async {
    final repo = await _pump(tester);

    expect(repo.calls, ['2026-11-01..2026-11-30 all base']);
    expect(_kpi(tester, 'kpi-balance'), r'Disponible | $12,000.00');
    expect(
      _kpi(tester, 'kpi-income'),
      r'Ingresos | $20,000.00 | 11 % vs. el periodo anterior',
    );
    expect(
      _kpi(tester, 'kpi-expense'),
      r'Gastos | $2,500.00 | 150 % vs. el periodo anterior',
    );
    expect(
      _kpi(tester, 'kpi-savings'),
      r'Ahorro | $17,500.00 | Guardaste el 88 % de lo que entró',
    );
    expect(_kpi(tester, 'kpi-cash-flow'), contains(r'$15,800.00'));
    expect(_kpi(tester, 'kpi-net-worth'), contains(r'$14,000.00'));
    expect(_kpi(tester, 'kpi-debts'), contains(r'$3,000.00'));
    expect(_kpi(tester, 'kpi-investments'), contains(r'$5,000.00'));

    expect(find.text('Ingresos vs. gastos (12 meses)'), findsOneWidget);
    expect(find.text(r'$1,500.00 · 60 %'), findsOneWidget);
    expect(find.text('Sin categoría'), findsOneWidget);
  });

  testWidgets('period, member and currency filters reach the database', (
    tester,
  ) async {
    final repo = await _pump(tester);

    await tester.tap(find.byKey(const Key('period-lastMonth')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('member-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beto').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD'));
    await tester.pumpAndSettle();

    expect(repo.calls, [
      '2026-11-01..2026-11-30 all base',
      '2026-10-01..2026-10-31 all base',
      '2026-10-01..2026-10-31 beto base',
      '2026-10-01..2026-10-31 beto USD',
    ]);
    expect(_kpi(tester, 'kpi-balance'), contains('12,000.00'));
    expect(_kpi(tester, 'kpi-balance'), contains('US'));
  });

  testWidgets('every trend tab draws without errors', (tester) async {
    await _pump(tester);
    for (final tab in [
      'Flujo de caja',
      'Vs. periodo anterior',
      'Vs. año pasado',
      'Ritmo de gasto',
      'Patrimonio',
    ]) {
      await tester.ensureVisible(find.widgetWithText(Tab, tab));
      await tester.tap(find.widgetWithText(Tab, tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('wide screens use the 12-column layout', (tester) async {
    await _pump(tester, size: const Size(1400, 1600));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('kpi-investments')), findsOneWidget);
  });

  test('period ranges', () {
    final today = DateTime(2026, 3, 15, 10);
    expect(DashboardPeriod.thisMonth.range(today), (
      DateTime(2026, 3),
      DateTime(2026, 3, 15),
    ));
    expect(DashboardPeriod.lastMonth.range(today), (
      DateTime(2026, 2),
      DateTime(2026, 2, 28),
    ));
    expect(DashboardPeriod.last3Months.range(today).$1, DateTime(2026));
    expect(DashboardPeriod.thisYear.range(today).$1, DateTime(2026));
    expect(
      const DashboardFilter().copyWith(currency: () => Currency.usd).currency,
      Currency.usd,
    );
  });
}
