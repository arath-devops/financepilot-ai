import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/categorization/domain/categorization.dart';
import 'package:financepilot/features/categorization/presentation/controllers/categorization_providers.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_categorization_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/fake_transaction_repository.dart';
import '../../helpers/pump_app.dart';

const _rule = CategoryRule(
  id: 'r1',
  merchant: 'papeleria lupita',
  categoryId: 'c1',
  categoryName: 'Supermercado',
  hits: 2,
);

Future<FakeCategorizationRepository> _pump(
  WidgetTester tester,
  FakeCategorizationRepository repo, {
  FakeTransactionRepository? transactions,
}) async {
  await pumpApp(
    tester,
    FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
    households: FakeHouseholdRepository(
      households: [FakeHouseholdRepository.home],
    ),
    transactions: transactions,
    location: Routes.categorization,
    size: const Size(800, 1400),
    extraOverrides: [categorizationRepositoryProvider.overrideWithValue(repo)],
  );
  return repo;
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets('shows how much the app sorted and runs the AI', (tester) async {
    final repo = await _pump(
      tester,
      FakeCategorizationRepository(
        statsValue: const CategorizationStats(
          total: 10,
          byKeyword: 6,
          pending: 4,
        ),
        rules: [_rule],
      ),
    );

    expect(
      _text(tester, 'auto-share'),
      'La app categorizó sola el 60 % de tus movimientos',
    );
    expect(
      _text(tester, 'pending-text'),
      'Faltan 4 por categorizar y 0 esperan que les eches un ojo.',
    );
    expect(find.text('papeleria lupita'), findsOneWidget);
    expect(find.text('Supermercado · lo corregiste 2 veces'), findsOneWidget);

    await tester.tap(find.byKey(const Key('run-ai')));
    await tester.pumpAndSettle();

    expect(repo.aiRuns, 1);
    expect(
      _text(tester, 'ai-result'),
      'Listo: 3 quedaron categorizados y 1 necesitan tu revisión.',
    );
    expect(
      _text(tester, 'auto-share'),
      'La app categorizó sola el 90 % de tus movimientos',
    );
  });

  testWidgets('says so when the AI is not configured', (tester) async {
    await _pump(
      tester,
      FakeCategorizationRepository(
        statsValue: const CategorizationStats(total: 2, pending: 2),
        aiError: const CategorizationFailure('503', aiUnavailable: true),
      ),
    );
    expect(
      find.text(
        'Aún no le has enseñado nada. Cuando cambies la categoría de un '
        'movimiento, aparecerá aquí.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('run-ai')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'La categorización con IA aún no está configurada en el servidor.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('changes and forgets a learned merchant', (tester) async {
    final repo = await _pump(
      tester,
      FakeCategorizationRepository(
        statsValue: const CategorizationStats(total: 1, byUser: 1),
        rules: [_rule],
      ),
    );

    await tester.tap(find.text('papeleria lupita'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ingresos').last);
    await tester.pumpAndSettle();
    expect(repo.updates, [('r1', 'c2')]);
    expect(find.text('Listo, reacomodamos sus movimientos.'), findsOneWidget);

    await tester.tap(find.byTooltip('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar').last);
    await tester.pumpAndSettle();
    expect(repo.ruleList, isEmpty);
    expect(find.text('papeleria lupita'), findsNothing);
  });

  testWidgets('review button opens movements without a category', (
    tester,
  ) async {
    final transactions = FakeTransactionRepository();
    await _pump(
      tester,
      FakeCategorizationRepository(
        statsValue: const CategorizationStats(total: 3, review: 1),
      ),
      transactions: transactions,
    );
    expect(find.byKey(const Key('run-ai')), findsNothing);
    await tester.tap(find.text('Ver los que faltan'));
    await tester.pumpAndSettle();
    expect(transactions.lastFilter?.uncategorized, isTrue);
    expect(find.text('Sin categoría'), findsWidgets);
  });

  test('editing a movement without touching its category keeps its source', () {
    final draft = TransactionDraft(
      accountId: 'a1',
      direction: TxDirection.expense,
      amount: 10,
      postedAt: DateTime(2026, 1, 2),
      description: 'OXXO',
      categoryId: 'c1',
      categoryEdited: false,
    );
    expect(draft.toRow().containsKey('category_id'), isFalse);
    expect(draft.toRow().containsKey('category_source'), isFalse);
    final edited = TransactionDraft(
      accountId: 'a1',
      direction: TxDirection.expense,
      amount: 10,
      postedAt: DateTime(2026, 1, 2),
      description: 'OXXO',
      categoryId: 'c1',
    );
    expect(edited.toRow()['category_source'], 'user');
  });
}
