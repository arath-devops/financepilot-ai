import 'package:financepilot/core/money/currency.dart';
import 'package:flutter/foundation.dart';

/// Values match the `tx_direction` enum in Postgres.
enum TxDirection {
  income,
  expense,
  transfer;

  static TxDirection parse(String value) =>
      values.firstWhere((d) => d.name == value, orElse: () => expense);
}

class Category {
  const new({
    required this.id,
    required this.name,
    required this.slug,
    required this.kind,
    this.icon,
    this.color,
  });

  final String id;
  final String name;
  final String slug;
  final TxDirection kind;
  final String? icon;
  final String? color;
}

/// A row of the movements list (`v_transactions`).
class Transaction {
  const new({
    required this.id,
    required this.accountId,
    required this.accountName,
    required this.postedAt,
    required this.description,
    required this.direction,
    required this.amount,
    required this.currency,
    required this.signedAmount,
    this.categoryId,
    this.categoryName,
    this.categoryIcon,
    this.categorySource,
    this.notes,
    this.transferGroup,
    this.imported = false,
  });

  factory fromRow(Map<String, dynamic> row) => Transaction(
    id: row['id'] as String,
    accountId: row['account_id'] as String,
    accountName: row['account_name'] as String,
    postedAt: DateTime.parse(row['posted_at'] as String),
    description: row['description_raw'] as String,
    direction: TxDirection.parse(row['direction'] as String),
    amount: (row['amount'] as num).toDouble(),
    currency: Currency.parse(row['currency'] as String),
    signedAmount: (row['signed_amount'] as num).toDouble(),
    categoryId: row['category_id'] as String?,
    categoryName: row['category_name'] as String?,
    categoryIcon: row['category_icon'] as String?,
    categorySource: row['category_source'] as String?,
    notes: row['notes'] as String?,
    transferGroup: row['transfer_group'] as String?,
    imported: row['import_job_id'] != null,
  );

  final String id;
  final String accountId;
  final String accountName;
  final DateTime postedAt;
  final String description;
  final TxDirection direction;
  final double amount;
  final Currency currency;
  final double signedAmount;
  final String? categoryId;
  final String? categoryName;
  final String? categoryIcon;

  /// Where the category came from: user, rule, keyword, ai or import.
  final String? categorySource;
  final String? notes;
  final String? transferGroup;
  final bool imported;

  bool get isTransfer => transferGroup != null;
}

/// Income or expense entered by hand.
class TransactionDraft {
  const new({
    required this.accountId,
    required this.direction,
    required this.amount,
    required this.postedAt,
    required this.description,
    this.categoryId,
    this.notes,
    this.categoryEdited = true,
  });

  final String accountId;
  final TxDirection direction;
  final double amount;
  final DateTime postedAt;
  final String description;
  final String? categoryId;
  final String? notes;

  /// False when editing a movement without touching its category, so an
  /// automatic category is not marked as chosen by the user.
  final bool categoryEdited;

  Map<String, dynamic> toRow() => {
    'account_id': accountId,
    'direction': direction.name,
    'amount': amount,
    'posted_at': dateOnly(postedAt),
    'description_raw': description.trim(),
    if (categoryEdited) ...{
      'category_id': categoryId,
      'category_source': categoryId == null ? null : 'user',
    },
    'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
  };
}

class TransferDraft {
  const new({
    required this.fromAccountId,
    required this.toAccountId,
    required this.amount,
    required this.postedAt,
    required this.description,
    this.toAmount,
  });

  final String fromAccountId;
  final String toAccountId;
  final double amount;

  /// Amount received when the accounts use different currencies.
  final double? toAmount;
  final DateTime postedAt;
  final String description;
}

@immutable
class TransactionFilter {
  const new({
    this.accountId,
    this.categoryId,
    this.direction,
    this.from,
    this.to,
    this.query = '',
    this.uncategorized = false,
  });

  final String? accountId;
  final String? categoryId;
  final TxDirection? direction;
  final DateTime? from;
  final DateTime? to;
  final String query;

  /// Only movements still waiting for a category.
  final bool uncategorized;

  bool get isEmpty =>
      accountId == null &&
      categoryId == null &&
      direction == null &&
      from == null &&
      to == null &&
      query.trim().isEmpty &&
      !uncategorized;

  TransactionFilter copyWith({
    String? Function()? accountId,
    String? Function()? categoryId,
    TxDirection? Function()? direction,
    (DateTime, DateTime)? Function()? range,
    String? query,
    bool? uncategorized,
  }) {
    final r = range?.call();
    return TransactionFilter(
      accountId: accountId != null ? accountId() : this.accountId,
      categoryId: categoryId != null ? categoryId() : this.categoryId,
      direction: direction != null ? direction() : this.direction,
      from: range != null ? r?.$1 : from,
      to: range != null ? r?.$2 : to,
      query: query ?? this.query,
      uncategorized: uncategorized ?? this.uncategorized,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TransactionFilter &&
      other.accountId == accountId &&
      other.categoryId == categoryId &&
      other.direction == direction &&
      other.from == from &&
      other.to == to &&
      other.query == query &&
      other.uncategorized == uncategorized;

  @override
  int get hashCode => Object.hash(
    accountId,
    categoryId,
    direction,
    from,
    to,
    query,
    uncategorized,
  );
}

String dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

class TransactionFailure implements Exception {
  const new(this.message, {this.network = false});

  final String message;
  final bool network;

  @override
  String toString() => 'TransactionFailure($message)';
}
