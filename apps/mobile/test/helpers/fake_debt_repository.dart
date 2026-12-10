import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/debts/domain/debt.dart';

class FakeDebtRepository implements DebtRepository {
  new([List<Debt>? debts]) : items = [...?debts];

  static Debt build({
    String id = 'd1',
    String name = 'Tarjeta',
    double balance = 3000,
    double rate = 0.48,
  }) => Debt(
    id: id,
    name: name,
    type: DebtType.creditCard,
    currency: Currency.mxn,
    balance: balance,
    annualRate: rate,
    minimumPayment: 500,
  );

  List<Debt> items;
  final plans = <String>[];
  final saved = <Debt>[];

  /// Highest rate first (avalanche) or smallest balance first (snowball).
  @override
  Future<DebtPlan> plan(
    String householdId,
    DebtStrategy strategy,
    double extra,
  ) async {
    plans.add('${strategy.name}:$extra');
    final open = items.where((d) => d.balance > 0).toList()
      ..sort(
        (a, b) => strategy == DebtStrategy.avalanche
            ? b.annualRate.compareTo(a.annualRate)
            : a.balance.compareTo(b.balance),
      );
    return DebtPlan(
      currency: Currency.mxn,
      totalInterest: 250,
      months: 5,
      items: [
        for (final (i, d) in open.indexed)
          DebtPlanItem(
            id: d.id!,
            priority: i + 1,
            recommendedPayment: 500 + (i == 0 ? extra : 0),
            payoffDate: DateTime(2027, 4 + i),
          ),
      ],
    );
  }

  @override
  Future<List<Debt>> list(String householdId) async => [...items];

  @override
  Future<void> save(String householdId, Debt debt) async {
    saved.add(debt);
    items = [...items, debt];
  }

  @override
  Future<void> delete(String id) async => items = [
    for (final d in items)
      if (d.id != id) d,
  ];
}
