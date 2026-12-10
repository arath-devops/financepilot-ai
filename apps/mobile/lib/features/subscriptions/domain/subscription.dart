import 'package:financepilot/core/money/currency.dart';

/// Values match the `frequency` and `subscription_status` enums in Postgres.
enum SubscriptionFrequency { weekly, biweekly, monthly, quarterly, yearly }

enum SubscriptionStatus { active, paused, cancelled, ignored }

/// A recurring charge the server detected (see `detect_subscriptions`).
class Subscription {
  const new({
    required this.id,
    required this.name,
    required this.amount,
    required this.currency,
    required this.frequency,
    required this.annualCost,
    required this.status,
    this.nextChargeDate,
  });

  factory fromRow(Map<String, dynamic> row) => Subscription(
    id: row['id'] as String,
    name: row['name'] as String,
    amount: (row['amount'] as num).toDouble(),
    currency: Currency.parse(row['currency'] as String),
    frequency: SubscriptionFrequency.values.byName(row['frequency'] as String),
    annualCost: (row['annual_cost'] as num).toDouble(),
    status: SubscriptionStatus.values.byName(row['status'] as String),
    nextChargeDate: row['next_charge_date'] == null
        ? null
        : DateTime.parse(row['next_charge_date'] as String),
  );

  final String id;
  final String name;
  final double amount;
  final Currency currency;
  final SubscriptionFrequency frequency;
  final double annualCost;
  final SubscriptionStatus status;
  final DateTime? nextChargeDate;
}

class SubscriptionFailure implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => 'SubscriptionFailure($message)';
}

abstract interface class SubscriptionRepository {
  /// The household's subscriptions, most expensive per year first.
  Future<List<Subscription>> list(String householdId);

  Future<void> setStatus(String id, SubscriptionStatus status);
}
