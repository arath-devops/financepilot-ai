import 'package:financepilot/features/budgets/domain/budget.dart';

/// In-memory budgets that answer like `budget_status`.
class FakeBudgetRepository implements BudgetRepository {
  new([List<Budget>? budgets]) : items = [...?budgets];

  static Budget build({
    String id = 'b1',
    String categoryId = 'c1',
    String name = 'Supermercado',
    String slug = 'supermercado',
    double amount = 1000,
    double spent = 850,
    double carried = 0,
    double projected = 0,
    BudgetHealth health = BudgetHealth.warning,
    String? memberId,
  }) => Budget(
    id: id,
    categoryId: categoryId,
    categoryName: name,
    categorySlug: slug,
    categoryIcon: 'shopping_cart',
    memberId: memberId,
    period: BudgetPeriod.monthly,
    amount: amount,
    currency: .mxn,
    from: DateTime(2026, 11),
    to: DateTime(2026, 11, 30),
    spent: spent,
    carried: carried,
    available: amount + carried,
    ratio: spent / (amount + carried),
    projected: projected,
    daysLeft: 10,
    health: health,
  );

  final List<Budget> items;
  final calls = <String>[];

  /// Next save fails as a duplicate.
  bool duplicate = false;

  @override
  Future<List<Budget>> status(String householdId) async => [...items];

  @override
  Future<void> save(String householdId, BudgetDraft draft) async {
    if (duplicate) {
      throw const BudgetFailure('duplicate', duplicate: true);
    }
    calls.add(
      'save:${draft.id}:${draft.categoryId}:${draft.memberId}:${draft.amount}:'
      '${draft.currency.code}:${draft.period.name}:${draft.rollover}',
    );
  }

  @override
  Future<void> delete(String budgetId) async {
    calls.add('delete:$budgetId');
    items.removeWhere((b) => b.id == budgetId);
  }
}
