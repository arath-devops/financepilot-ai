import 'package:financepilot/features/accounts/domain/account.dart';

abstract interface class AccountRepository {
  Future<List<Account>> list(String householdId);

  Future<List<Institution>> institutions();

  Future<void> create(String householdId, AccountDraft draft);

  Future<void> update(String accountId, AccountDraft draft);

  Future<void> delete(String accountId);
}
