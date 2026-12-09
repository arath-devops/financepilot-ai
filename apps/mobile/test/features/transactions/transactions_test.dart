import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_account_repository.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/fake_transaction_repository.dart';
import '../../helpers/pump_app.dart';

FakeAuthRepository signedIn() =>
    FakeAuthRepository(const Authenticated(FakeAuthRepository.user));

FakeHouseholdRepository home() =>
    FakeHouseholdRepository(households: [FakeHouseholdRepository.home]);

FakeAccountRepository twoAccounts() => FakeAccountRepository([
  FakeAccountRepository.build(
    id: 'a1',
    name: 'Nómina',
    type: AccountType.debit,
    balance: 1000,
  ),
  FakeAccountRepository.build(
    id: 'a2',
    name: 'Ahorro',
    type: AccountType.savings,
    balance: 0,
  ),
]);

void main() {
  group('domain', () {
    test('draft row keeps the date only and drops empty notes', () {
      final draft = TransactionDraft(
        accountId: 'a1',
        direction: TxDirection.expense,
        amount: 99.5,
        postedAt: DateTime(2026, 3, 7, 18, 30),
        description: '  OXXO ',
        categoryId: 'c1',
        notes: '  ',
      );
      expect(draft.toRow(), {
        'account_id': 'a1',
        'direction': 'expense',
        'amount': 99.5,
        'posted_at': '2026-03-07',
        'description_raw': 'OXXO',
        'category_id': 'c1',
        'category_source': 'user',
        'notes': null,
      });
    });

    test('filter copyWith can set and clear fields', () {
      const empty = TransactionFilter();
      final f = empty.copyWith(
        accountId: () => 'a1',
        range: () => (DateTime(2026), DateTime(2026, 2)),
        query: 'oxxo',
      );
      expect(f.isEmpty, isFalse);
      expect(f.from, DateTime(2026));
      expect(f.copyWith(accountId: () => null).accountId, isNull);
      expect(f.copyWith(range: () => null).from, isNull);
      expect(
        f,
        empty.copyWith(
          accountId: () => 'a1',
          range: () => (DateTime(2026), DateTime(2026, 2)),
          query: 'oxxo',
        ),
      );
    });
  });

  testWidgets('lists movements grouped by day with signed amounts', (
    tester,
  ) async {
    final txs = FakeTransactionRepository([
      FakeTransactionRepository.build(
        id: 't1',
        description: 'OXXO',
        signed: -85.5,
      ),
      FakeTransactionRepository.build(
        id: 't2',
        description: 'Quincena',
        signed: 15000,
        postedAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
    ]);
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: twoAccounts(),
      transactions: txs,
      location: Routes.transactions,
    );
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Ayer'), findsOneWidget);
    expect(find.text(r'-$85.50'), findsOneWidget);
    expect(find.text(r'$15,000.00'), findsOneWidget);
  });

  testWidgets('search and direction filters reach the repository', (
    tester,
  ) async {
    final txs = FakeTransactionRepository([
      FakeTransactionRepository.build(
        id: 't1',
        description: 'OXXO',
        signed: -85.5,
      ),
      FakeTransactionRepository.build(
        id: 't2',
        description: 'Netflix',
        signed: -199,
      ),
    ]);
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: twoAccounts(),
      transactions: txs,
      location: Routes.transactions,
    );
    await tester.enterText(find.byType(TextField), 'netf');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(txs.lastFilter?.query, 'netf');
    expect(find.text('OXXO'), findsNothing);
    expect(find.text('Netflix'), findsOneWidget);

    await tester.ensureVisible(find.text('Ingreso'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ingreso'));
    await tester.pumpAndSettle();
    expect(txs.lastFilter?.direction, TxDirection.income);
    expect(find.text('No hay movimientos con estos filtros.'), findsOneWidget);

    await tester.ensureVisible(find.text('Quitar filtros'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar filtros'));
    await tester.pumpAndSettle();
    expect(txs.lastFilter?.isEmpty, isTrue);
    expect(find.text('OXXO'), findsOneWidget);
  });

  testWidgets('adds an expense with a category', (tester) async {
    final txs = FakeTransactionRepository();
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: twoAccounts(),
      transactions: txs,
      location: Routes.transactions,
    );
    expect(find.text('Aún no hay movimientos.'), findsOneWidget);
    await tester.tap(find.text('Agregar movimiento'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('tx-amount')), '250.75');
    await tester.enterText(find.byKey(const Key('tx-description')), 'Walmart');
    await tester.ensureVisible(find.text('Sin categoría'));
    await tester.tap(find.text('Sin categoría'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supermercado').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('tx-save')));
    await tester.tap(find.byKey(const Key('tx-save')));
    await tester.pumpAndSettle();

    expect(txs.calls, ['create:a1:expense:250.75:Walmart:c1']);
    expect(find.text('Walmart'), findsOneWidget);
  });

  testWidgets('rejects zero amounts and same-account transfers', (
    tester,
  ) async {
    final txs = FakeTransactionRepository();
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: twoAccounts(),
      transactions: txs,
      location: Routes.newTransaction,
    );
    await tester.tap(find.text('Transferencia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahorro (MXN)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nómina (MXN)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tx-amount')), '0');
    await tester.ensureVisible(find.byKey(const Key('tx-save')));
    await tester.tap(find.byKey(const Key('tx-save')));
    await tester.pumpAndSettle();

    expect(find.text('Debe ser mayor que cero'), findsOneWidget);
    expect(find.text('Elige dos cuentas distintas'), findsOneWidget);
    expect(txs.calls, isEmpty);
  });

  testWidgets('creates a transfer between two accounts', (tester) async {
    final txs = FakeTransactionRepository();
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: twoAccounts(),
      transactions: txs,
      location: Routes.newTransaction,
    );
    await tester.tap(find.text('Transferencia'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tx-amount')), '500');
    await tester.ensureVisible(find.byKey(const Key('tx-save')));
    await tester.tap(find.byKey(const Key('tx-save')));
    await tester.pumpAndSettle();
    expect(txs.calls, ['transfer:a1:a2:500.0']);
  });

  testWidgets('deletes a movement after confirming', (tester) async {
    final txs = FakeTransactionRepository([
      FakeTransactionRepository.build(
        id: 't1',
        description: 'OXXO',
        signed: -85.5,
      ),
    ]);
    await pumpApp(
      tester,
      signedIn(),
      households: home(),
      accounts: twoAccounts(),
      transactions: txs,
      location: Routes.transactions,
    );
    await tester.tap(find.text('OXXO'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();

    expect(txs.calls, ['delete:t1']);
    expect(find.text('Aún no hay movimientos.'), findsOneWidget);
  });
}
