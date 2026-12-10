import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/categorization/data/supabase_categorization_repository.dart';
import 'package:financepilot/features/categorization/domain/categorization.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'categorization_providers.g.dart';

@Riverpod(keepAlive: true)
CategorizationRepository categorizationRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableCategorizationRepository();
  }
  return SupabaseCategorizationRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<CategorizationStats> categorizationStats(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const CategorizationStats();
  return await ref.watch(categorizationRepositoryProvider).stats(household.id);
}

@riverpod
Future<List<CategoryRule>> categoryRules(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(categorizationRepositoryProvider).rules(household.id);
}
