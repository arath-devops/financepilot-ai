import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/subscriptions/domain/subscription.dart';

class FakeSubscriptionRepository implements SubscriptionRepository {
  new([List<Subscription>? subs]) : items = [...?subs];

  static Subscription build({
    String id = 's1',
    String name = 'Netflix',
    double amount = 249,
    SubscriptionFrequency frequency = SubscriptionFrequency.monthly,
    SubscriptionStatus status = SubscriptionStatus.active,
  }) => Subscription(
    id: id,
    name: name,
    amount: amount,
    currency: Currency.mxn,
    frequency: frequency,
    annualCost: amount * 12,
    status: status,
    nextChargeDate: DateTime(2026, 12, 15),
  );

  List<Subscription> items;
  final calls = <String>[];

  @override
  Future<List<Subscription>> list(String householdId) async => [...items];

  @override
  Future<void> setStatus(String id, SubscriptionStatus status) async {
    calls.add('$id:${status.name}');
    items = [
      for (final s in items)
        if (s.id == id)
          Subscription(
            id: s.id,
            name: s.name,
            amount: s.amount,
            currency: s.currency,
            frequency: s.frequency,
            annualCost: s.annualCost,
            status: status,
            nextChargeDate: s.nextChargeDate,
          )
        else
          s,
    ];
  }
}
