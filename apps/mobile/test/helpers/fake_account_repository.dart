import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/accounts/domain/account_repository.dart';

/// In-memory accounts. Converts with fixed rates to MXN, like the database view.
class FakeAccountRepository implements AccountRepository {
  new([List<Account>? accounts]) : accounts = [...?accounts];

  static const Map<Currency, double> rates = {
    Currency.mxn: 1.0,
    Currency.usd: 20.0,
    Currency.eur: 21.0,
  };

  final List<Account> accounts;
  final calls = <String>[];

  static Account build({
    required String id,
    required String name,
    required AccountType type,
    required double balance,
    Currency currency = Currency.mxn,
  }) {
    final base = balance * rates[currency]!;
    return Account(
      id: id,
      ownerId: 'u1',
      name: name,
      type: type,
      currency: currency,
      balance: balance,
      baseCurrency: Currency.mxn,
      balanceBase: base,
      netWorthBase: type.isLiability ? -base.abs() : base,
    );
  }

  @override
  Future<List<Account>> list(String householdId) async => [...accounts];

  @override
  Future<List<Institution>> institutions() async => const [
    Institution(id: 'bbva', name: 'BBVA'),
    Institution(id: 'nu', name: 'Nu'),
  ];

  @override
  Future<void> create(String householdId, AccountDraft draft) async {
    calls.add(
      'create:$householdId:${draft.name}:${draft.type.dbValue}:'
      '${draft.currency.code}:${draft.balance}:${draft.last4}:${draft.visibility.name}',
    );
    accounts.add(
      build(
        id: 'a${accounts.length + 1}',
        name: draft.name,
        type: draft.type,
        balance: draft.balance,
        currency: draft.currency,
      ),
    );
  }

  @override
  Future<void> update(String accountId, AccountDraft draft) async {
    calls.add('update:$accountId:${draft.name}:${draft.balance}');
  }

  @override
  Future<void> delete(String accountId) async {
    calls.add('delete:$accountId');
    accounts.removeWhere((a) => a.id == accountId);
  }
}
