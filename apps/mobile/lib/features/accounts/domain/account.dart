import 'package:financepilot/core/money/currency.dart';

/// Values match the `account_type` enum in Postgres.
enum AccountType {
  debit,
  savings,
  creditCard('credit_card'),
  loan,
  investment,
  cash,
  wallet;

  new([this._db]);

  final String? _db;

  String get dbValue => _db ?? name;

  /// Balances that are owed: they subtract from net worth.
  bool get isLiability => this == creditCard || this == loan;

  static AccountType parse(String value) =>
      values.firstWhere((t) => t.dbValue == value, orElse: () => debit);
}

/// Values match the `visibility` enum in Postgres.
enum AccountVisibility { private, household }

class Institution {
  const new({required this.id, required this.name, this.color});

  final String id;
  final String name;
  final String? color;
}

/// An account as shown in lists: its own balance plus the converted one.
class Account {
  const new({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.type,
    required this.currency,
    required this.balance,
    required this.baseCurrency,
    required this.balanceBase,
    required this.netWorthBase,
    this.institutionId,
    this.creditLimit,
    this.last4,
    this.visibility = AccountVisibility.household,
    this.isActive = true,
  });

  factory fromRow(Map<String, dynamic> row) => Account(
    id: row['id'] as String,
    ownerId: row['owner_id'] as String,
    name: row['name'] as String,
    type: AccountType.parse(row['type'] as String),
    currency: Currency.parse(row['currency'] as String),
    balance: (row['current_balance'] as num).toDouble(),
    baseCurrency: Currency.parse(row['base_currency'] as String),
    balanceBase: (row['balance_base'] as num).toDouble(),
    netWorthBase: (row['net_worth_base'] as num).toDouble(),
    institutionId: row['institution_id'] as String?,
    creditLimit: (row['credit_limit'] as num?)?.toDouble(),
    last4: row['last4'] as String?,
    visibility: AccountVisibility.values.byName(row['visibility'] as String),
    isActive: row['is_active'] as bool? ?? true,
  );

  final String id;
  final String ownerId;
  final String name;
  final AccountType type;
  final Currency currency;
  final double balance;
  final Currency baseCurrency;
  final double balanceBase;
  final double netWorthBase;
  final String? institutionId;
  final double? creditLimit;
  final String? last4;
  final AccountVisibility visibility;
  final bool isActive;

  AccountDraft toDraft() => AccountDraft(
    name: name,
    type: type,
    currency: currency,
    balance: balance,
    institutionId: institutionId,
    creditLimit: creditLimit,
    last4: last4,
    visibility: visibility,
  );
}

/// What the form sends to create or edit an account.
class AccountDraft {
  const new({
    required this.name,
    required this.type,
    required this.currency,
    required this.balance,
    this.institutionId,
    this.creditLimit,
    this.last4,
    this.visibility = AccountVisibility.household,
  });

  final String name;
  final AccountType type;
  final Currency currency;
  final double balance;
  final String? institutionId;
  final double? creditLimit;
  final String? last4;
  final AccountVisibility visibility;

  Map<String, dynamic> toRow() => {
    'name': name.trim(),
    'type': type.dbValue,
    'currency': currency.code,
    'current_balance': balance,
    'institution_id': institutionId,
    'credit_limit': type == AccountType.creditCard ? creditLimit : null,
    'last4': (last4?.isEmpty ?? true) ? null : last4,
    'visibility': visibility.name,
  };
}

/// Accounts of the current household and their net worth in its base currency.
class AccountsOverview {
  const new({required this.accounts, required this.baseCurrency});

  final List<Account> accounts;
  final Currency baseCurrency;

  double get netWorth =>
      accounts.where((a) => a.isActive).fold(0, (s, a) => s + a.netWorthBase);

  double get assets => accounts
      .where((a) => a.isActive && !a.type.isLiability)
      .fold(0, (s, a) => s + a.netWorthBase);

  double get liabilities => accounts
      .where((a) => a.isActive && a.type.isLiability)
      .fold(0, (s, a) => s - a.netWorthBase);
}

class AccountFailure implements Exception {
  const new(this.message, {this.network = false});

  final String message;
  final bool network;

  @override
  String toString() => 'AccountFailure($message)';
}
