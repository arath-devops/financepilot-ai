import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/goals/domain/goal.dart';

class FakeGoalRepository implements GoalRepository {
  new([List<Goal>? goals]) : items = [...?goals];

  static Goal build({
    String id = 'g1',
    String name = 'Fondo de emergencia',
    double current = 3000,
    double target = 10000,
    DateTime? estimatedDate,
  }) => Goal(
    id: id,
    name: name,
    currency: Currency.mxn,
    targetAmount: target,
    currentAmount: current,
    progress: current / target,
    estimatedDate: estimatedDate,
  );

  List<Goal> items;
  final created = <GoalDraft>[];
  final contributions = <String>[];

  @override
  Future<List<Goal>> list(String householdId) async => [...items];

  @override
  Future<void> create(String householdId, GoalDraft draft) async {
    created.add(draft);
    items = [
      ...items,
      build(
        id: 'g${items.length + 1}',
        name: draft.name,
        current: 0,
        target: draft.targetAmount,
      ),
    ];
  }

  @override
  Future<void> contribute(
    String householdId,
    String goalId,
    double amount,
  ) async {
    contributions.add('$goalId:$amount');
    items = [
      for (final g in items)
        if (g.id == goalId)
          build(
            id: g.id,
            name: g.name,
            current: g.currentAmount + amount,
            target: g.targetAmount,
          )
        else
          g,
    ];
  }

  @override
  Future<void> delete(String id) async => items = [
    for (final g in items)
      if (g.id != id) g,
  ];
}
