import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/subscriptions/data/supabase_subscription_repository.dart';
import 'package:financepilot/features/subscriptions/domain/subscription.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'subscription_providers.g.dart';

@Riverpod(keepAlive: true)
SubscriptionRepository subscriptionRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableSubscriptionRepository();
  }
  return SupabaseSubscriptionRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<List<Subscription>> subscriptions(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(subscriptionRepositoryProvider).list(household.id);
}
