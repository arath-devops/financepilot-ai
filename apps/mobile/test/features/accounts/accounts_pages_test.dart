import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_account_repository.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

FakeAuthRepository signedIn() =>
    FakeAuthRepository(const Authenticated(FakeAuthRepository.user));

FakeHouseholdRepository home() =>
    FakeHouseholdRepository(households: [FakeHouseholdRepository.home]);

void main() {
  testWidgets('dashboard invites to add the first account', (tester) async {
    final accounts = FakeAccountRepository();
    await pumpApp(tester, signedIn(), households: home(), accounts: accounts);

    expect(
      find.text('Agrega tu primera cuenta para ver tu patrimonio.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Agrega tu primera cuenta'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Agregar cuenta'), findsOneWidget);
  });

  testWidgets('creates an account and shows the net worth', (tester) async {
    final accounts = FakeAccountRepository();
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: accounts,
      location: Routes.newAccount,
    );

    await tester.enterText(find.byKey(const Key('account-name')), 'Nómina');
    await tester.enterText(
      find.byKey(const Key('account-balance')),
      '12,500.50',
    );
    await tester.enterText(find.byKey(const Key('account-last4')), '4321');
    await tester.ensureVisible(find.byKey(const Key('account-save')));
    await tester.tap(find.byKey(const Key('account-save')));
    await tester.pumpAndSettle();

    expect(accounts.calls, [
      'create:h1:Nómina:debit:MXN:12500.5:4321:household',
    ]);
    await goTo(tester, Routes.accounts);
    expect(find.text('Nómina'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('net-worth'))).data,
      r'$12,500.50',
    );
  });

  testWidgets('validates name, amount and last 4 digits', (tester) async {
    final accounts = FakeAccountRepository();
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: accounts,
      location: Routes.newAccount,
    );
    await tester.enterText(find.byKey(const Key('account-balance')), 'abc');
    await tester.enterText(find.byKey(const Key('account-last4')), '12');
    await tester.ensureVisible(find.byKey(const Key('account-save')));
    await tester.tap(find.byKey(const Key('account-save')));
    await tester.pumpAndSettle();

    expect(find.text('Campo obligatorio'), findsOneWidget);
    expect(find.text('Monto no válido'), findsOneWidget);
    expect(find.text('Escribe exactamente 4 dígitos'), findsOneWidget);
    expect(accounts.calls, isEmpty);
  });

  testWidgets('lists accounts with converted and negative balances', (
    tester,
  ) async {
    final accounts = FakeAccountRepository([
      FakeAccountRepository.build(
        id: 'a1',
        name: 'Ahorro USD',
        type: AccountType.savings,
        balance: 100,
        currency: Currency.usd,
      ),
      FakeAccountRepository.build(
        id: 'a2',
        name: 'Tarjeta',
        type: AccountType.creditCard,
        balance: 500,
      ),
    ]);
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: accounts,
      location: Routes.accounts,
    );

    expect(find.text(r'US$100.00'), findsOneWidget);
    expect(find.text(r'≈ $2,000.00'), findsOneWidget);
    expect(find.text(r'-$500.00'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('net-worth'))).data,
      r'$1,500.00',
    );
  });

  testWidgets('deletes an account after confirming', (tester) async {
    final accounts = FakeAccountRepository([
      FakeAccountRepository.build(
        id: 'a1',
        name: 'Cartera',
        type: AccountType.cash,
        balance: 300,
      ),
    ]);
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: accounts,
      location: Routes.accounts,
    );
    await tester.tap(find.text('Cartera'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();

    expect(accounts.calls, ['delete:a1']);
    expect(
      find.text('Agrega tu primera cuenta para ver tu patrimonio.'),
      findsOneWidget,
    );
  });
}
