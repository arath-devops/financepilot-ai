import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/debts/data/supabase_debt_repository.dart';
import 'package:financepilot/features/debts/domain/debt.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'debt_providers.g.dart';

@Riverpod(keepAlive: true)
DebtRepository debtRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableDebtRepository();
  }
  return SupabaseDebtRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<List<Debt>> debts(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(debtRepositoryProvider).list(household.id);
}

@riverpod
Future<DebtPlan?> debtPlan(Ref ref, DebtStrategy strategy, double extra) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return null;
  // Recalculate whenever the debts change.
  await ref.watch(debtsProvider.future);
  return await ref
      .watch(debtRepositoryProvider)
      .plan(household.id, strategy, extra);
}
