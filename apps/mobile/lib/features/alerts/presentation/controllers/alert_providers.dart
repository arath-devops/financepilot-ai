import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/alerts/data/supabase_alert_repository.dart';
import 'package:financepilot/features/alerts/domain/alert.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'alert_providers.g.dart';

@Riverpod(keepAlive: true)
AlertRepository alertRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableAlertRepository();
  }
  return SupabaseAlertRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<List<AppAlert>> alerts(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(alertRepositoryProvider).recent(household.id);
}

/// How many alerts are waiting to be read (drives the bell badge).
@riverpod
int unreadAlerts(Ref ref) =>
    ref.watch(alertsProvider).value?.where((a) => a.unread).length ?? 0;
