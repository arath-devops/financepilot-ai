import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/budgets/data/supabase_budget_repository.dart';
import 'package:financepilot/features/budgets/domain/budget.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'budget_providers.g.dart';

@Riverpod(keepAlive: true)
BudgetRepository budgetRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableBudgetRepository();
  }
  return SupabaseBudgetRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<List<Budget>> budgets(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(budgetRepositoryProvider).status(household.id);
}
