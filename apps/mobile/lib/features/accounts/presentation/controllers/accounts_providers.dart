import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/accounts/data/supabase_account_repository.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/accounts/domain/account_repository.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'accounts_providers.g.dart';

@Riverpod(keepAlive: true)
AccountRepository accountRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableAccountRepository();
  }
  return SupabaseAccountRepository(ref.watch(supabaseClientProvider));
}

/// Accounts of the current household, or null when the user has none yet.
@riverpod
Future<AccountsOverview?> accountsOverview(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return null;
  final accounts = await ref
      .watch(accountRepositoryProvider)
      .list(household.id);
  return AccountsOverview(
    accounts: accounts,
    baseCurrency: household.baseCurrency,
  );
}

@Riverpod(keepAlive: true)
Future<List<Institution>> institutions(Ref ref) =>
    ref.watch(accountRepositoryProvider).institutions();
