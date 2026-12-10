import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/forecast/data/supabase_financial_health_repository.dart';
import 'package:financepilot/features/forecast/domain/financial_health.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'financial_health_providers.g.dart';

@Riverpod(keepAlive: true)
FinancialHealthRepository financialHealthRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableFinancialHealthRepository();
  }
  return SupabaseFinancialHealthRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<FinancialHealth> financialHealth(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const FinancialHealth();
  return await ref.watch(financialHealthRepositoryProvider).load(household.id);
}
