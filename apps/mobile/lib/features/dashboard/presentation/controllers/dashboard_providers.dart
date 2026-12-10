import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/dashboard/data/supabase_dashboard_repository.dart';
import 'package:financepilot/features/dashboard/domain/dashboard.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'dashboard_providers.g.dart';

@Riverpod(keepAlive: true)
DashboardRepository dashboardRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableDashboardRepository();
  }
  return SupabaseDashboardRepository(ref.watch(supabaseClientProvider));
}

/// "Today" for the period ranges. Tests pin it.
@Riverpod(keepAlive: true)
DateTime Function() clock(Ref ref) => DateTime.now;

@Riverpod(keepAlive: true)
class DashboardFilterState extends _$DashboardFilterState {
  @override
  DashboardFilter build() => const DashboardFilter();

  // A method reads better than a setter at call sites: notifier.set(filter).
  // ignore: use_setters_to_change_properties
  void set(DashboardFilter filter) => state = filter;
}

@riverpod
Future<DashboardData?> dashboardData(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return null;
  final filter = ref.watch(dashboardFilterStateProvider);
  final (from, to) = filter.period.range(ref.watch(clockProvider)());
  return await ref
      .watch(dashboardRepositoryProvider)
      .load(
        household.id,
        from: from,
        to: to,
        memberId: filter.memberId,
        currency: filter.currency,
      );
}
