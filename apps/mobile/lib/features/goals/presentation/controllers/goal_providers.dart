import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/goals/data/supabase_goal_repository.dart';
import 'package:financepilot/features/goals/domain/goal.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'goal_providers.g.dart';

@Riverpod(keepAlive: true)
GoalRepository goalRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableGoalRepository();
  }
  return SupabaseGoalRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<List<Goal>> goals(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(goalRepositoryProvider).list(household.id);
}
