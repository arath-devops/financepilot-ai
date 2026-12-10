import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/budgets/domain/budget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_budget_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(WidgetTester tester, FakeBudgetRepository budgets) =>
    pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
      households: FakeHouseholdRepository(
        households: [FakeHouseholdRepository.home],
        members: const [
          FakeHouseholdRepository.ana,
          FakeHouseholdRepository.beto,
        ],
      ),
      budgets: budgets,
      location: Routes.budgets,
    );

void main() {
  testWidgets('explains what budgets are for when there are none', (
    tester,
  ) async {
    await _pump(tester, FakeBudgetRepository());
    expect(find.textContaining('Aún no tienes presupuestos'), findsOneWidget);
    expect(find.byKey(const Key('budget-new')), findsOneWidget);
  });

  testWidgets('shows spending, what is left, the pace and the status', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeBudgetRepository([
        FakeBudgetRepository.build(
          slug: 'alimentacion',
          name: 'Alimentación',
          spent: 1200,
          health: BudgetHealth.over,
        ),
        FakeBudgetRepository.build(id: 'b2', projected: 1400, memberId: 'u2'),
        FakeBudgetRepository.build(
          id: 'b3',
          slug: 'transporte',
          name: 'Transporte',
          spent: 200,
          carried: 700,
          health: BudgetHealth.ok,
        ),
      ]),
    );

    final over = find.byKey(const Key('budget-alimentacion'));
    expect(
      find.descendant(of: over, matching: find.text(r'$1,200.00 de $1,000.00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: over, matching: find.text(r'Te pasaste por $200.00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: over, matching: find.text('Sobre el tope')),
      findsOneWidget,
    );

    final pace = find.byKey(const Key('budget-supermercado'));
    expect(
      find.descendant(
        of: pace,
        matching: find.text('Supermercado · Beto Ruiz'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: pace,
        matching: find.textContaining(r'A este ritmo cerrarás en $1,400.00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: pace, matching: find.text('Cerca del tope')),
      findsOneWidget,
    );

    final rollover = find.byKey(const Key('budget-transporte'));
    expect(
      find.descendant(
        of: rollover,
        matching: find.textContaining(r'Incluye $700.00 que sobraron'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('creates a budget from the form', (tester) async {
    final repo = FakeBudgetRepository();
    await _pump(tester, repo);

    await tester.tap(find.byKey(const Key('budget-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supermercado').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('budget-amount')), '2,500');
    await tester.tap(find.text('Por semana'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pumpAndSettle();

    expect(repo.calls, ['save:null:c1:null:2500.0:MXN:weekly:false']);
    expect(find.text('Presupuesto guardado'), findsOneWidget);
  });

  testWidgets('rejects an empty amount and explains duplicates', (
    tester,
  ) async {
    final repo = FakeBudgetRepository()..duplicate = true;
    await _pump(tester, repo);

    await tester.tap(find.byKey(const Key('budget-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supermercado').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pumpAndSettle();
    expect(find.text('Escribe un monto mayor a cero'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('budget-amount')), '800');
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ya hay un presupuesto'), findsOneWidget);
  });

  testWidgets('edits and deletes an existing budget', (tester) async {
    final repo = FakeBudgetRepository([FakeBudgetRepository.build()]);
    await _pump(tester, repo);

    await tester.tap(find.byKey(const Key('budget-supermercado')));
    await tester.pumpAndSettle();
    expect(find.text('Editar presupuesto'), findsOneWidget);
    await tester.tap(find.byKey(const Key('budget-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar').last);
    await tester.pumpAndSettle();

    expect(repo.calls, ['delete:b1']);
    expect(find.textContaining('Aún no tienes presupuestos'), findsOneWidget);
  });
}
