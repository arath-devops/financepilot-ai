import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/debts/presentation/controllers/debt_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_debt_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(WidgetTester tester, FakeDebtRepository debts) => pumpApp(
  tester,
  FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
  households: FakeHouseholdRepository(
    households: [FakeHouseholdRepository.home],
  ),
  location: '/more/debts',
  extraOverrides: [debtRepositoryProvider.overrideWithValue(debts)],
);

Finder _priority(String id) => find.descendant(
  of: find.byKey(Key('debt-$id')),
  matching: find.byType(CircleAvatar),
);

void main() {
  testWidgets('orders debts by the chosen strategy and uses the extra', (
    tester,
  ) async {
    final debts = FakeDebtRepository([
      FakeDebtRepository.build(),
      FakeDebtRepository.build(
        id: 'd2',
        name: 'Préstamo',
        balance: 1000,
        rate: 0,
      ),
    ]);
    await _pump(tester, debts);

    expect(find.textContaining('Sin deudas en 5 meses'), findsOneWidget);
    expect(
      find.descendant(of: _priority('d1'), matching: find.text('1')),
      findsOneWidget,
    );

    await tester.tap(find.text('Bola de nieve'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: _priority('d2'), matching: find.text('1')),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(const Key('debt-extra')), '300');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(debts.plans.last, 'snowball:300.0');
    expect(find.textContaining(r'Paga $800.00 este mes'), findsOneWidget);
  });

  testWidgets('adds a debt with its rate in percent', (tester) async {
    final debts = FakeDebtRepository();
    await _pump(tester, debts);
    expect(find.textContaining('Aún no registras deudas'), findsOneWidget);

    await tester.tap(find.byKey(const Key('debt-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('debt-name')), 'BBVA Azul');
    await tester.enterText(find.byKey(const Key('debt-balance')), '12,000');
    await tester.enterText(find.byKey(const Key('debt-rate')), '45');
    await tester.enterText(find.byKey(const Key('debt-minimum')), '900');
    await tester.tap(find.byKey(const Key('debt-save')));
    await tester.pumpAndSettle();

    final d = debts.saved.single;
    expect(
      (d.name, d.balance, d.annualRate, d.minimumPayment),
      ('BBVA Azul', 12000.0, 0.45, 900.0),
    );
    expect(find.text('BBVA Azul'), findsOneWidget);
  });
}
