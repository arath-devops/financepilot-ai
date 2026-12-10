import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/rules/data/supabase_rule_repository.dart';
import 'package:financepilot/features/rules/domain/rule.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'rule_providers.g.dart';

@Riverpod(keepAlive: true)
RuleRepository ruleRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableRuleRepository();
  }
  return SupabaseRuleRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<List<FinancialRule>> rules(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(ruleRepositoryProvider).rules(household.id);
}

@riverpod
Future<List<Insight>> insights(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(ruleRepositoryProvider).insights(household.id);
}
